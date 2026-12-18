import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/database/ledger/az_schema.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 服务层：新增负债（贷款 / 分期）—— 页面「新增」走的同一条写入口。
///
/// 锁的是账务契约：实收金额 = 本金 − 服务费、剩余本金 = 合同本金、
/// 新建时只生成第 1 期 pending、一次性类不排期、非法录入整体回滚。
void main() {
  late AzFlows f;

  setUp(() async => f = await AzFlows.create());
  tearDown(() async => f.dispose());

  group('新增贷款', () {
    test('等额本息：次表计算列与首期待还都按合同口径落库', () async {
      final int account = await f.liquidAccount();
      final int id = await f.createLoan(accountId: account);

      final Map<String, Object?> debt = await f.debtRow(id);
      expect(debt['liability_type'], '贷款');
      expect(debt['name'], '房贷');
      expect(debt['end_date'], isNotNull, reason: '按期类到期日由起始日 + 期数推出');

      final Map<String, Object?> sub =
          await f.debtSubRow('az_liability_loan', debtId: id);
      // 合同本金是原样录入的值；计算列由服务统一补成两位小数字符串。
      expect(sub['loan_amount'], '100000');
      expect(sub['service_fee'], '1000.00');
      expect(sub['actual_received_amount'], '99000.00',
          reason: '实收 = 本金 − 服务费');
      expect(sub['remaining_principal'], '100000.00',
          reason: '初始剩余本金 = 合同本金');
      expect(sub['paid_terms'], 0);
      expect(sub['repay_method'], 'equal_installment');
      expect((sub['annual_rate'] as num).toDouble(), closeTo(0.048, 1e-9));

      final List<Map<String, Object?>> plans =
          await f.repayPlans('az_liability_loan_repay', id);
      expect(plans.length, 1, reason: '新建只允许生成第 1 期，禁止排满 12 期');
      expect(plans.first['term_no'], 1);
      expect(plans.first['state'], anyOf('pending', 'overdue'));
      expect(plans.first['record_source'], 'auto');
      expect(plans.first['remaining_after'], isNull, reason: '还完才回填剩余本金');
      expect(
        double.parse(plans.first['interest_part'].toString()),
        closeTo(400, 0.01),
        reason: '首期利息 = 100000 × 4.8% ÷ 12',
      );
      expect(
        double.parse(plans.first['principal_part'].toString()),
        greaterThan(0),
      );
    });

    test('放款到账账户只做绑定，不产生任何资金流水', () async {
      final int account = await f.liquidAccount();
      await f.createLoan(accountId: account);
      expect(await f.balanceOf(account), '10000', reason: '不放款，余额停在开户值');
      expect((await f.entriesOf(account)).length, 0);
    });

    test('一次性还本付息：不排还款计划', () async {
      final int id = await f.createLoan(method: 'lump_sum', terms: 0);
      expect(await f.repayPlans('az_liability_loan_repay', id), isEmpty);
    });

    test('负债不按名称查重：同名贷款可以共存', () async {
      await f.createLoan(name: '房贷');
      expect(await f.createLoan(name: '房贷'), greaterThan(0));
      expect(await f.countRows('az_liabilities'), 2);
    });

    test('上一笔已归档，仍可建同名负债（归档行不占名字）', () async {
      final int first = await f.createLoan(name: '房贷');
      await f.write.setLiabilityArchived(first, true);
      expect(await f.createLoan(name: '房贷'), greaterThan(0));
      expect(await f.countRows('az_liabilities'), 2);
      expect((await f.debtRow(first))['archived'], 1);
    });

    test('非法录入整体回滚：金额、方式、期数、一次性到期日', () async {
      // 本金必须 > 0
      await expectThrows<ArgumentError>(() => f.createLoan(amount: '0'));
      // 还款方式封闭枚举
      await expectThrows<ArgumentError>(() => f.createLoan(method: '未知方式'));
      // 按期类必须填总期数
      await expectThrows<ArgumentError>(() => f.createLoan(terms: 0));
      // 服务费不能超过本金
      await expectThrows<ArgumentError>(
        () => f.createLoan(amount: '1000', fee: '2000'),
      );
      // 一次性类缺结束时间
      await expectThrows<ArgumentError>(
        () => f.write.createEntry(
          AzSchema.byCode('贷款')!,
          <String, Object?>{
            'name': '一次性借款',
            'icon_key': 'accounts',
            'start_date': DateTime.now().millisecondsSinceEpoch,
          },
          <String, Object?>{'loan_amount': '5000', 'repay_method': 'lump_sum'},
        ),
      );

      expect(await f.countRows('az_liabilities'), 0, reason: '失败的新增不得留半条记录');
      expect(await f.countRows('az_liability_loan'), 0);
      expect(await f.countRows('az_liability_loan_repay'), 0);
    });
  });

  group('新增分期', () {
    test('分期落库并生成首期待还，到期日由期数推出', () async {
      final int account = await f.liquidAccount();
      final int id = await f.createInstallment(accountId: account);

      final Map<String, Object?> debt = await f.debtRow(id);
      expect(debt['liability_type'], '分期');

      final Map<String, Object?> sub =
          await f.debtSubRow('az_liability_installment', debtId: id);
      expect(sub['installment_amount'], '6000');
      expect(sub['total_terms'], 6);
      expect(sub['remaining_principal'], '6000.00');
      expect(sub['paid_terms'], 0);

      final List<Map<String, Object?>> plans =
          await f.repayPlans('az_liability_installment_repay', id);
      expect(plans.length, 1);
      expect(double.parse(plans.first['principal_part'].toString()),
          closeTo(1000, 0.01));
      // 分期不计利息（默认 0 费率）。
      expect(double.parse(plans.first['interest_part'].toString()), 0);
    });

    test('分期总额 / 期数越界被拒', () async {
      await expectThrows<ArgumentError>(() => f.createInstallment(amount: '0'));
      await expectThrows<ArgumentError>(() => f.createInstallment(terms: 61));
      expect(await f.countRows('az_liability_installment'), 0);
    });
  });
}
