import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';

import '../support/az_flows.dart';

/// 国内信用卡 / 消费分期真实账单口径：等本等费。
/// 每期本金 = 分期总额 / 总期数，每期息费 = 分期总额 × 对应费率，
/// 都固定不随剩余本金递减；提前还清的 fee 承接本期手续费 + 剩余手续费。
void main() {
  group('唯一真源：每期息费按分期总额固定', () {
    AzSettleBreakdown breakdown(
      double remaining, {
      String rule = 'charge_all_remaining',
      double? ratio,
    }) =>
        AzLiabilityService.settleBreakdownOf(
      installmentAmount: 12000,
      remainingPrincipal: remaining,
      paidTerms: 2,
      totalTerms: 12,
      annualRate: 0,
      perTermFeeRate: 0.006,
      rule: rule,
      ratio: ratio,
    );

    test('剩余本金变化不影响每期手续费与剩余手续费', () {
      final AzSettleBreakdown early = breakdown(10000);
      final AzSettleBreakdown late = breakdown(1000);
      expect(early.perTermFee, closeTo(72, 1e-9));
      expect(late.perTermFee, closeTo(72, 1e-9));
      expect(early.perTermInterest, 0);
      // 剩余期数 = 12 − 2 − 1 = 9；按固定每期手续费算，不按剩余本金。
      expect(early.remainingFee, closeTo(648, 1e-9));
      expect(late.remainingFee, closeTo(648, 1e-9));
      expect(early.total, closeTo(10000 + 72 + 648, 1e-9));
    });

    test('按比例收违约金仍以剩余本金为基数', () {
      // 现实违约金口径是「剩余未结转本金 × 费率」，与等本等费的计费基数不同。
      final AzSettleBreakdown b =
          breakdown(10000, rule: 'ratio_of_remaining', ratio: 0.03);
      expect(b.extraFee, closeTo(300, 1e-9));
      expect(b.remainingFee, 0);
      expect(b.total, closeTo(10000 + 72 + 300, 1e-9));
    });

    test('年利率与每期费率都按分期总额折算，可同时填、各归各列', () {
      final AzSettleBreakdown b = AzLiabilityService.settleBreakdownOf(
        installmentAmount: 12000,
        remainingPrincipal: 3000,
        paidTerms: 9,
        totalTerms: 12,
        annualRate: 0.06,
        perTermFeeRate: 0.006,
        rule: 'waive_unbilled',
      );
      expect(b.perTermInterest, closeTo(60, 1e-9)); // 12000 × 6% ÷ 12
      expect(b.perTermFee, closeTo(72, 1e-9));
      expect(b.total, closeTo(3000 + 60 + 72, 1e-9));
    });

    test('AzSettleFacts.breakdown 只委托静态入口，不另算公式', () {
      const AzSettleFacts facts = AzSettleFacts(
        installmentAmount: 12000,
        remainingPrincipal: 10000,
        paidTerms: 2,
        totalTerms: 12,
        annualRate: 0,
        perTermFeeRate: 0.006,
      );
      expect(
        facts.breakdown(rule: 'charge_all_remaining').total,
        breakdown(10000).total,
      );
    });
  });

  group('真库：逐期账单固定、提前还清留痕', () {
    late AzFlows f;
    setUp(() async => f = await AzFlows.create());
    tearDown(() async => f.dispose());

    Future<List<Map<String, Object?>>> plans(int id) =>
        f.repayPlans('az_liability_installment_repay', id);

    Future<Map<String, Object?>> live(int id) async =>
        (await plans(id)).firstWhere((Map<String, Object?> r) =>
            r['state'] == 'pending' || r['state'] == 'overdue');

    Future<void> payCurrent(int id) async {
      final Map<String, Object?> plan = await live(id);
      final double due = AzLiabilityService.dueTotalOf(plan);
      await f.uow.run((txn) async {
        await f.write.liability.markPlanPaidIn(
          txn,
          liabilityId: id,
          planId: plan['id'] as int,
          repaidAmount: due,
          repaidAt: DateTime.now(),
          isInstallment: true,
        );
      });
    }

    Future<int> setup({
      String amount = '12000',
      num terms = 12,
      num feeRate = 0.006,
      num annualRate = 0,
    }) async {
      final int account = await f.liquidAccount(balance: '100000');
      return f.createInstallment(
        accountId: account,
        amount: amount,
        terms: terms,
        annualRate: annualRate,
        perTermFeeRate: feeRate,
      );
    }

    test('12 期逐期账单：本金 1000、手续费 72 每期固定，末期尾差归零', () async {
      final int id = await setup();
      for (int i = 1; i <= 12; i++) {
        final Map<String, Object?> plan = await live(id);
        expect(plan['term_no'], i);
        expect(double.parse(plan['principal_part'].toString()),
            closeTo(1000, 0.005),
            reason: '第 $i 期本金必须仍按分期总额 / 总期数，不随剩余本金递减');
        expect(double.parse(plan['fee'].toString()), closeTo(72, 0.005),
            reason: '第 $i 期手续费必须仍按分期总额 × 每期费率');
        expect(double.parse(plan['interest_part'].toString()), 0);
        await payCurrent(id);
      }
      expect((await f.debtRow(id))['status'], 'settled');
      // 12 期 × 72 = 864，分期总亏损为逐项累加的手续费。
      expect(double.parse((await f.debtRow(id))['total_loss'].toString()),
          closeTo(864, 0.005));
      expect((await plans(id))
          .where((Map<String, Object?> r) =>
              r['state'] == 'pending' || r['state'] == 'overdue')
          .length, 0);
    });

    test('期数除不尽时尾差放末期，前几期仍固定', () async {
      final int id = await setup(amount: '10000', terms: 7, feeRate: 0.005);
      for (int i = 1; i <= 6; i++) {
        final Map<String, Object?> plan = await live(id);
        expect(double.parse(plan['principal_part'].toString()),
            closeTo(1428.57, 0.005));
        expect(double.parse(plan['fee'].toString()), closeTo(50, 0.005));
        await payCurrent(id);
      }
      final Map<String, Object?> last = await live(id);
      expect(last['term_no'], 7);
      expect(double.parse(last['principal_part'].toString()),
          closeTo(1428.58, 0.005),
          reason: '末期补齐累计尾差，保证 remaining_after 归零');
      expect(double.parse(last['fee'].toString()), closeTo(50, 0.005));
      await payCurrent(id);
      expect((await f.debtSubRow('az_liability_installment', debtId: id))[
          'remaining_principal'], '0.00');
    });

    test('提前还清：fee 整数分承接本期手续费 + 剩余各期手续费', () async {
      final int id = await setup();
      await payCurrent(id);
      await payCurrent(id);
      await f.uow.run((txn) async {
        await f.write.liability.settleInstallmentIn(
          txn,
          liabilityId: id,
          repaidAmount: 10800,
          repaidAt: DateTime.now(),
          settleRule: 'charge_all_remaining',
        );
      });
      final Map<String, Object?> paid =
          (await plans(id)).firstWhere((Map<String, Object?> r) =>
              r['record_source'] == 'user' && r['state'] == 'paid');
      // 本期 72 + 剩余 9 期 × 72 = 720；已还 2 期各 72，合计正好 12 期 864。
      expect(double.parse(paid['fee'].toString()), closeTo(720, 0.005));
      expect(paid['note'].toString().contains('本期手续费 72.00 元'), isTrue);
      expect(double.parse((await f.debtRow(id))['total_loss'].toString()),
          closeTo(864, 0.005));
      expect((await f.debtRow(id))['status'], 'settled');
    });
  });
}
