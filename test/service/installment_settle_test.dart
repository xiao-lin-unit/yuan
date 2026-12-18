import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 分期提前还清：金额构成唯一真源、实还额由用户填、二次确认、
/// 无论能否覆盖参考值都结清、分期详情页历史还款段（统-21 / 枚-7 / IF-Z18）。
void main() {
  const AzSettleFacts facts = AzSettleFacts(
    installmentAmount: 6000,
    remainingPrincipal: 6000,
    paidTerms: 2,
    totalTerms: 6,
    annualRate: 0.06,
    perTermFeeRate: 0.005,
  );

  AzSettleBreakdown bd({
    required String rule,
    double? ratio,
    double? fee,
  }) =>
      facts.breakdown(rule: rule, ratio: ratio, serviceFee: fee);

  group('金额构成唯一真源 settleBreakdownOf', () {
    test('本期息费按分期总额固定算出（等本等费）', () {
      final AzSettleBreakdown b = bd(rule: 'waive_unbilled');
      expect(b.remainingPrincipal, 6000);
      expect(b.perTermFee, closeTo(30, 1e-9));
      expect(b.perTermInterest, closeTo(30, 1e-9)); // 6000 × 6% ÷ 12
      expect(b.remainingFee, 0);
      expect(b.extraFee, 0);
      expect(b.total, closeTo(6060, 1e-9));
    });

    test('五规则各段与合计', () {
      // 剩余期数 = 6 - 2 - 1 = 3
      expect(bd(rule: 'waive_unbilled').total, closeTo(6060, 1e-9));
      expect(bd(rule: 'charge_all_remaining').remainingFee,
          closeTo(90, 1e-9));
      expect(bd(rule: 'charge_all_remaining').total, closeTo(6150, 1e-9));
      expect(bd(rule: 'charge_one_more').remainingFee, closeTo(30, 1e-9));
      expect(bd(rule: 'charge_one_more').total, closeTo(6090, 1e-9));
      expect(bd(rule: 'ratio_of_remaining', ratio: 0.03).extraFee,
          closeTo(180, 1e-9));
      expect(bd(rule: 'ratio_of_remaining', ratio: 0.03).total,
          closeTo(6240, 1e-9));
      expect(bd(rule: 'extra_service_fee', fee: 200).extraFee,
          closeTo(200, 1e-9));
      expect(bd(rule: 'extra_service_fee', fee: 200).total,
          closeTo(6260, 1e-9));
    });

    test('缺输入按 0、末期剩余期数夹到 0、与静态入口调用结果一致', () {
      expect(bd(rule: 'ratio_of_remaining').extraFee, 0);
      expect(bd(rule: 'extra_service_fee').extraFee, 0);
      const AzSettleFacts last = AzSettleFacts(
        installmentAmount: 6000,
        remainingPrincipal: 1000,
        paidTerms: 5,
        totalTerms: 6,
        annualRate: 0,
        perTermFeeRate: 0.01,
      );
      expect(last.breakdown(rule: 'charge_all_remaining').remainingFee, 0);
      // AzSettleFacts.breakdown 只是委托，不允许另算一套。
      expect(
        facts.breakdown(rule: 'charge_one_more').total,
        AzLiabilityService.settleBreakdownOf(
          installmentAmount: 6000,
          remainingPrincipal: 6000,
          paidTerms: 2,
          totalTerms: 6,
          annualRate: 0.06,
          perTermFeeRate: 0.005,
          rule: 'charge_one_more',
        ).total,
      );
    });
  });

  group('真库：实还额取用户填的值，参考合计只作提示', () {
    late AzFlows f;
    setUp(() async => f = await AzFlows.create());
    tearDown(() async => f.dispose());

    /// 建分期并把次表的两个费率调到可验算的数值（等价于用户录入了费率）。
    Future<int> setup() async {
      final int account = await f.liquidAccount();
      final int id = await f.createInstallment(accountId: account);
      await f.db.update(
        'az_liability_installment',
        <String, Object?>{
          'remaining_principal': '6000.00',
          'paid_terms': 2,
          'total_terms': 6,
          'annual_rate': 0.06,
          'per_term_fee_rate': 0.005,
        },
        where: 'liability_id = ?',
        whereArgs: <Object?>[id],
      );
      return id;
    }

    Future<void> settle(
      int id,
      String rule, {
      required double repaidAmount,
      double? ratio,
      double? fee,
    }) =>
        f.uow.run((txn) async {
          await f.write.liability.settleInstallmentIn(
            txn,
            liabilityId: id,
            repaidAmount: repaidAmount,
            repaidAt: DateTime.now(),
            settleRule: rule,
            ruleRatio: ratio,
            serviceFee: fee,
          );
        });

    Future<Map<String, Object?>> paidRow(int id) async =>
        (await f.repayPlans('az_liability_installment_repay', id))
            .firstWhere((Map<String, Object?> r) => r['state'] == 'paid');

    test('收齐剩余各期手续费：写库金额等于用户填的金额', () async {
      final int id = await setup();
      await settle(id, 'charge_all_remaining', repaidAmount: 6100);
      final Map<String, Object?> paid = await paidRow(id);
      final AzSettleBreakdown b = facts.breakdown(rule: 'charge_all_remaining');
      expect(double.parse(paid['repaid_amount'].toString()),
          closeTo(6100, 0.005),
          reason: '实还额取用户填的值，不取参考合计 ${b.total}');
      expect(double.parse(paid['principal_part'].toString()),
          closeTo(b.remainingPrincipal, 0.005));
      expect(double.parse(paid['interest_part'].toString()),
          closeTo(b.perTermInterest, 0.005));
      expect(double.parse(paid['fee'].toString()),
          closeTo(b.perTermFee + b.remainingFee, 0.005),
          reason: '原 auto 计划 cancelled 后，本期手续费由 user 记录整数分承接');
      expect(double.parse(paid['penalty_amount'].toString()), 0);
      expect(paid['remaining_after'], '0.00');
      expect(paid['settle_rule'], 'charge_all_remaining');
      expect(paid['note'].toString().contains('按规则参考合计'), isTrue);

      final Map<String, Object?> sub =
          await f.debtSubRow('az_liability_installment', debtId: id);
      expect(sub['remaining_principal'], '0.00');
      expect((await f.debtRow(id))['status'], 'settled');
      // 分期总亏损仍为逐项累加，与构成行各段息费一致，不受实还额影响。
      expect(double.parse((await f.debtRow(id))['total_loss'].toString()),
          closeTo(b.perTermInterest + b.perTermFee + b.remainingFee, 0.005));
    });

    test('按剩余本金比例：比例与服务费只写对应列', () async {
      final int id = await setup();
      await settle(id, 'ratio_of_remaining', repaidAmount: 6240, ratio: 0.03);
      final Map<String, Object?> paid = await paidRow(id);
      final AzSettleBreakdown b =
          facts.breakdown(rule: 'ratio_of_remaining', ratio: 0.03);
      expect(double.parse(paid['repaid_amount'].toString()),
          closeTo(6240, 0.005));
      expect(double.parse(paid['penalty_amount'].toString()),
          closeTo(b.extraFee, 0.005));
      expect(double.parse(paid['settle_rule_ratio'].toString()),
          closeTo(0.03, 1e-9));
      expect(paid['settle_service_fee'], isNull);
      expect(double.parse(paid['fee'].toString()),
          closeTo(b.perTermFee, 0.005));
    });

    test('另收一笔服务费：服务费只进 penalty_amount', () async {
      final int id = await setup();
      await settle(id, 'extra_service_fee', repaidAmount: 6260, fee: 200);
      final Map<String, Object?> paid = await paidRow(id);
      final AzSettleBreakdown b =
          facts.breakdown(rule: 'extra_service_fee', serviceFee: 200);
      expect(double.parse(paid['repaid_amount'].toString()),
          closeTo(6260, 0.005));
      expect(double.parse(paid['penalty_amount'].toString()),
          closeTo(b.extraFee, 0.005));
      expect(paid['settle_service_fee'], '200');
      expect(paid['settle_rule_ratio'], isNull);
    });

    test('用户填的金额远低于参考合计也照样结清，不生成后续计划', () async {
      final int id = await setup();
      await settle(id, 'charge_all_remaining', repaidAmount: 100);
      final Map<String, Object?> paid = await paidRow(id);
      expect(double.parse(paid['repaid_amount'].toString()),
          closeTo(100, 0.005));
      expect((await f.debtRow(id))['status'], 'settled');
      expect(
          (await f.repayPlans('az_liability_installment_repay', id))
              .where((Map<String, Object?> r) =>
                  r['state'] == 'pending' || r['state'] == 'overdue')
              .length,
          0);
      expect((await f.debtSubRow('az_liability_installment', debtId: id))[
          'remaining_principal'], '0.00');
    });

    test('实还金额 <= 0、规则非法 / 必填缺失在事务内拒绝', () async {
      final int id = await setup();
      await expectThrows<ArgumentError>(
          () => settle(id, 'waive_unbilled', repaidAmount: 0));
      await expectThrows<ArgumentError>(
          () => settle(id, 'not_a_rule', repaidAmount: 100));
      await expectThrows<ArgumentError>(
          () => settle(id, 'ratio_of_remaining', repaidAmount: 100));
      await expectThrows<ArgumentError>(
          () => settle(id, 'extra_service_fee', repaidAmount: 100));
      // 拒绝后债务状态不变，不产生已还记录。
      expect((await f.debtRow(id))['status'], isNot('settled'));
      expect(
          (await f.repayPlans('az_liability_installment_repay', id))
              .where((Map<String, Object?> r) => r['state'] == 'paid')
              .length,
          0);
    });
  });

  group('静态契约：分期只走提前还清', () {
    String rd(String p) => File(p).readAsStringSync();

    test('弹层有实还金额输入框、参考构成只作提示、无结清开关与部分提前还模式', () {
      final String sheet =
          rd('lib/screens/ledger/az_sheets/az_installment_prepay_sheet.dart');
      expect(sheet.contains('settleAll'), isFalse);
      expect(sheet.contains('partialMode'), isFalse);
      expect(sheet.contains("key: 'amount'"), isTrue);
      expect(sheet.contains('本次实还金额'), isTrue);
      expect(sheet.contains('按规则参考'), isTrue);
      expect(sheet.contains('实际扣款以「本次实还金额」输入框为准'), isTrue);
      expect(sheet.contains("afterKey: 'amount'"), isTrue);
      expect(sheet.contains('提前还清'), isTrue);
      expect(sheet.contains('SheetBreakdownRow'), isTrue);
      expect(sheet.contains('settleBreakdownOf'), isFalse,
          reason: '弹层只经 AzSettleFacts.breakdown 委托唯一真源');
      expect(sheet.contains("'ratio_of_remaining'"), isTrue);
      expect(sheet.contains("'extra_service_fee'"), isTrue);
      expect(sheet.contains('hiddenKeys:'), isTrue);
      expect(sheet.contains('referenceAmount'), isFalse,
          reason: '参考合计只在弹层内展示，不进结果类');
    });

    test('确认还清后二次确认，说明用户金额与自动结清后果', () {
      final String sheet =
          rd('lib/screens/ledger/az_sheets/az_installment_prepay_sheet.dart');
      expect(sheet.contains("title: '确认提前还清'"), isTrue);
      expect(sheet.contains('你本次填写的实还金额是'), isTrue);
      expect(sheet.contains('确认后该笔分期将自动结清结束'), isTrue);
      expect(sheet.contains('无论本次金额能否覆盖参考合计都按你填的金额入账'),
          isTrue);
      expect(sheet.contains("primaryLabel: '确认结清'"), isTrue);
      expect(sheet.contains('if (!confirmed) return null;'), isTrue);
    });

    test('等本等费：分期总额是每期息费唯一计费基数', () {
      final String svc = rd('lib/service/ledger/az_liability_service.dart');
      expect(svc.contains('installmentAmount'), isTrue);
      expect(svc.contains('_floor2(installmentAmount * perTermFeeRate)'),
          isTrue);
      expect(svc.contains('_floor2(installmentAmount * annualRate / 12)'),
          isTrue);
      expect(svc.contains("_floor2(amount * _rate(sub['per_term_fee_rate']))"),
          isTrue);
      expect(svc.contains('remaining * _rate'), isFalse,
          reason: '分期息费不得再按剩余本金递减');
      final String detail = rd('lib/screens/ledger/liability_detail_screen.dart');
      expect(detail.contains("installmentAmount: sub?.money('installment_amount')"),
          isTrue);
    });

    test('请求类与服务层不再有死字段，实还额参数贯通', () {
      final String req = rd('lib/service/ledger/az_repayment_service.dart');
      expect(req.contains('settleAll'), isFalse);
      expect(req.contains('partialMode'), isFalse);
      expect(req.contains('repaidAmount: request.amount'), isTrue);
      final String svc = rd('lib/service/ledger/az_liability_service.dart');
      expect(svc.contains('partialMode'), isFalse);
      expect(svc.contains('settleBreakdownOf'), isTrue);
      expect(svc.contains('class AzSettleFacts'), isTrue);
      expect(svc.contains('class AzSettleBreakdown'), isTrue);
      expect(svc.contains('final double effectiveAmount = repaidAmount;'),
          isTrue);
    });

    test('详情页分期历史还款段与四分支分发', () {
      final String s = rd('lib/screens/ledger/liability_detail_screen.dart');
      expect(s.contains("isInstallment ? '提前还清' : '提前还款'"), isTrue);
      expect(s.contains('settleFacts: settleFacts'), isTrue);
      expect(s.contains('④ 分期 · 提前还清'), isTrue);
      expect(s.contains('settleAll'), isFalse);
      final String sec =
          rd('lib/screens/ledger/liability_detail/installment_sections.dart');
      expect(sec.contains('buildRepayHistoryBlock'), isTrue);
      expect(sec.contains('AzInstallmentRepayHistory'), isTrue);
      expect(sec.contains('azInstallmentRepayTotals'), isTrue);
      expect(sec.contains('azInstallmentRepayGroups'), isTrue);
      expect(sec.contains('AppLedgerList'), isTrue);
    });

    test('文档口径同步', () {
      expect(rd('doc/项目规范与契约.md').contains('统-21'), isTrue);
      expect(rd('doc/项目规范与契约.md').contains('E28'), isTrue);
      expect(rd('doc/资产表结构草案.md').contains('E28'), isTrue);
      expect(rd('doc/软件设计想法.md').contains('提前还清'), isTrue);
    });
  });
}
