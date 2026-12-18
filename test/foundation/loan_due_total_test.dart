import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';

import '../support/db_harness.dart';

/// 地基：当期应还口径与提前还款公式的「同源性」。
///
/// 违约金那次是公式推导错（用扣掉违约金后的净额反推违约金）。本组防的是
/// 同族错误：同一个业务概念，主路径用正确公式 / 完整字段，补充路径漏项或
/// 另造一套简化公式。
void main() {
  group('dueTotalOf 唯一口径', () {
    test('四项相加，罚费不能漏；缺列与脏值按 0', () {
      expect(
        AzLiabilityService.dueTotalOf(<String, Object?>{
          'principal_part': '100.00',
          'interest_part': '5.00',
          'fee': '1.00',
          'penalty_amount': '3.50',
        }),
        closeTo(109.50, 0.0001),
      );
      expect(AzLiabilityService.dueTotalOf(<String, Object?>{}), 0);
      expect(
        AzLiabilityService.dueTotalOf(<String, Object?>{
          'principal_part': '100',
          'interest_part': 'abc',
        }),
        100,
      );
      // 只有罚费时也不能被吞掉。
      expect(
        AzLiabilityService.dueTotalOf(<String, Object?>{
          'penalty_amount': '12.34',
        }),
        closeTo(12.34, 0.0001),
      );
    });
  });

  group('真 SQLite：逾期贷款走「提前还款 + 先还本期」', () {
    late Database db;
    late AzLiabilityService liability;
    late int accountId;
    late int liabilityId;
    late int subId;
    late Map<String, Object?> sub;
    late int planId;

    final int now = DateTime.now().millisecondsSinceEpoch;
    // 2024-01-01，让首条 pending 的应还日落在过去，扫描后产生罚息。
    const int startMs = 1704067200000;

    setUp(() async {
      db = await openTestDb();
      liability = AzLiabilityService(AzDao());
      accountId = await db.insert(AccountDb.accountsTable, <String, Object?>{
        'kind': 'liquid',
        'type': 'cash',
        'name': '还款卡',
        'balance': '100000.00',
        'initial_balance': '100000.00',
        'is_liquid': 1,
        'include_in_net_worth': 1,
        'created_at': now,
        'updated_at': now,
      });
      liabilityId = await db.insert(AzDb.az_liabilities, <String, Object?>{
        'book_id': 'default',
        'liability_type': '贷款',
        'name': '逾期房贷',
        'status': 'normal',
        'total_loss': '1400.00',
        'start_date': startMs,
        'link_account_id': accountId,
        'created_at': now,
        'updated_at': now,
      });
      sub = <String, Object?>{
        'loan_amount': '10000.00',
        'service_fee': '200.00',
        'actual_received_amount': '9800.00',
        'remaining_principal': '7000.00',
        'opening_paid_terms': 12,
        'opening_repaid_total': '4200.00',
        'opening_repaid_principal': '3000.00',
        'repay_method': 'equal_installment',
        'annual_rate': 0.06,
        'total_terms': 36,
        'term_unit': 'month',
        'repay_day': 15,
        'overdue_penalty_rate': 0.09,
        'prepay_penalty_rate': 0,
        'has_collateral': 0,
        'paid_terms': 12,
      };
      subId = await db.insert(AzDb.az_liability_loan, <String, Object?>{
        'liability_id': liabilityId,
        ...sub,
        'created_at': now,
        'updated_at': now,
      });
      planId = await liability.createFirstPendingIn(
        db,
        liabilityId: liabilityId,
        subId: subId,
        isInstallment: false,
        sub: sub,
        main: <String, Object?>{'start_date': startMs},
      );
      expect(
        await liability.overdueScanIn(
          db,
          liabilityId: liabilityId,
          now: DateTime.now(),
        ),
        1,
      );
    });
    tearDown(() async => db.close());

    Future<Map<String, Object?>> row(int id) async =>
        (await db.query(AzDb.az_liability_loan_repay,
            where: 'id = ?', whereArgs: <Object?>[id])).first;

    Future<Map<String, Object?>> subRow() async =>
        (await db.query(AzDb.az_liability_loan,
            where: 'liability_id = ?', whereArgs: <Object?>[liabilityId]))
            .first;

    Future<Map<String, Object?>> mainRow() async =>
        (await db.query(AzDb.az_liabilities,
            where: 'id = ?', whereArgs: <Object?>[liabilityId])).first;

    double cents(String? s) =>
        s == null ? 0 : (double.parse(s) * 100).round().toDouble();

    test('罚息不蒸发、不误冲本金，撤回后逐分回到扫描前', () async {
      final Map<String, Object?> plan = await row(planId);
      final double penalty = cents(plan['penalty_amount'] as String?);
      expect(penalty, greaterThan(0), reason: '前提：确实扫出了逾期罚息');
      final double principal = cents(plan['principal_part'] as String?);
      final double dueTotal = AzLiabilityService.dueTotalOf(plan);
      final double lossBefore = cents((await mainRow())['total_loss'] as String?);
      expect((await mainRow())['status'], 'overdue');

      final AzRepayOutcome out = await liability.prepayLoanIn(
        db,
        liabilityId: liabilityId,
        repaidAmount: dueTotal,
        repaidAt: DateTime.now(),
        repayAccountId: accountId,
        payCurrentTerm: true,
        hasPenalty: false,
      );

      // ① 罚息被新 user 记录承接留痕，且构成写进 note。
      final Map<String, Object?> paid = await row(out.repayId);
      expect(cents(paid['penalty_amount'] as String?), penalty);
      expect(paid['note'], contains('承接当期罚费'));
      // cancelled 计划本身也保留罚息数字，撤回时可恢复。
      expect(cents((await row(planId))['penalty_amount'] as String?), penalty);
      expect((await row(planId))['state'], 'cancelled');

      // ② 剩余本金只减本期本金，罚息不能被当成「还本金」冲掉。
      expect(cents((await subRow())['remaining_principal'] as String?),
          700000 - principal);

      // ③ 总亏损变化 = 实还 − 本金 − 罚息（罚息在还款前已作为「未付逾期
      // 罚息」计入 lossBefore，还款后转为已付、体现在恒等式差额里，不双计）。
      // 旧口径漏掉 currentTotal 的罚息，把它当本金冲掉、又让 cancelled
      // 计划的罚息从 overdue 集合蒸发，结果比正确值恰少一个罚息 X。
      final double lossAfter = cents((await mainRow())['total_loss'] as String?);
      expect(lossAfter - lossBefore, dueTotal * 100 - principal - penalty);
      expect(lossAfter, greaterThan(lossBefore));

      // ④ 撤回后逐分回到扫描前，且计划带着罚息一起恢复。
      final AzWithdrawOutcome undo =
          await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
      expect(undo.repayId, out.repayId);
      expect(cents((await mainRow())['total_loss'] as String?), lossBefore);
      expect(cents((await subRow())['remaining_principal'] as String?), 700000);
      final Map<String, Object?> restored = await row(planId);
      expect(restored['state'], isIn(<String>['pending', 'overdue']));
      expect(cents(restored['penalty_amount'] as String?), penalty);
    });
  });

  group('真 SQLite：提前还款后当期本息与生成计划同源', () {
    late Database db;
    late AzLiabilityService liability;
    late int accountId;
    late int liabilityId;
    late int subId;
    Map<String, Object?> sub = <String, Object?>{};
    final int now = DateTime.now().millisecondsSinceEpoch;
    const int startMs = 1704067200000;

    Future<void> seed(String method) async {
      db = await openTestDb();
      liability = AzLiabilityService(AzDao());
      accountId = await db.insert(AccountDb.accountsTable, <String, Object?>{
        'kind': 'liquid',
        'type': 'cash',
        'name': '还款卡',
        'balance': '100000.00',
        'initial_balance': '100000.00',
        'is_liquid': 1,
        'include_in_net_worth': 1,
        'created_at': now,
        'updated_at': now,
      });
      liabilityId = await db.insert(AzDb.az_liabilities, <String, Object?>{
        'book_id': 'default',
        'liability_type': '贷款',
        'name': '公式同源',
        'status': 'normal',
        'total_loss': '1400.00',
        'start_date': startMs,
        'link_account_id': accountId,
        'created_at': now,
        'updated_at': now,
      });
      sub = <String, Object?>{
        'loan_amount': '10000.00',
        'service_fee': '200.00',
        'actual_received_amount': '9800.00',
        'remaining_principal': '7000.00',
        'opening_paid_terms': 12,
        'opening_repaid_total': '4200.00',
        'opening_repaid_principal': '3000.00',
        'repay_method': method,
        'annual_rate': 0.06,
        'total_terms': 36,
        'term_unit': 'month',
        'repay_day': 15,
        'overdue_penalty_rate': 0,
        'prepay_penalty_rate': 0,
        'has_collateral': 0,
        'paid_terms': 12,
      };
      subId = await db.insert(AzDb.az_liability_loan, <String, Object?>{
        'liability_id': liabilityId,
        ...sub,
        'created_at': now,
        'updated_at': now,
      });
      await liability.createFirstPendingIn(
        db,
        liabilityId: liabilityId,
        subId: subId,
        isInstallment: false,
        sub: sub,
        main: <String, Object?>{'start_date': startMs},
      );
    }

    tearDown(() async => db.close());

    Future<Map<String, Object?>> live() async => (await db.query(
          AzDb.az_liability_loan_repay,
          where: 'liability_id = ? AND state IN (?, ?)',
          whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
          orderBy: 'term_no ASC',
          limit: 1,
        )).first;

    Future<void> prepay(double amount) async {
      await liability.prepayLoanIn(
        db,
        liabilityId: liabilityId,
        repaidAmount: amount,
        repaidAt: DateTime.now(),
        repayAccountId: accountId,
        payCurrentTerm: false,
        hasPenalty: false,
      );
    }

    test('先息后本：当期本金必须仍为 0，不能被等额本金公式覆盖', () async {
      await seed('interest_first');
      await prepay(500);
      final Map<String, Object?> plan = await live();
      expect(plan['principal_part'], '0.00',
          reason: '旧 _recurrentPending 一律 remaining/rest，会冒出本金');
      // 利息按新剩余本金 6500 × 月利率 0.005 = 32.50。
      expect(plan['interest_part'], '32.50');
    });

    test('等额本息：当期仍是年金月供，不是 remaining / 剩余期数', () async {
      await seed('equal_installment');
      await prepay(500);
      final Map<String, Object?> plan = await live();
      const double p = 6500;
      const double r = 0.06 / 12;
      const int n = 24; // 36 − opening_paid_terms 12
      final double factor = r *
          math.pow(1 + r, n).toDouble() /
          (math.pow(1 + r, n) - 1).toDouble();
      final double monthly = (p * factor * 100 + 1e-6).floorToDouble() / 100;
      final double sum =
          double.parse(plan['principal_part'] as String) +
              double.parse(plan['interest_part'] as String);
      expect(sum, closeTo(monthly, 0.005));
      expect(double.parse(plan['principal_part'] as String),
          isNot(closeTo(p / n, 0.005)),
          reason: '不能再出现等额本金口径');
    });
  });

  group('静态契约', () {
    String rd(String p) => File(p).readAsStringSync();
    final String svc = rd('lib/service/ledger/az_liability_service.dart');
    final String screen = rd('lib/screens/ledger/liability_detail_screen.dart');

    test('当期应还 = dueTotalOf 唯一口径，三处调用同源', () {
      expect(svc.contains(
          'static double dueTotalOf(Map<String, Object?> plan)'), isTrue);
      expect('dueTotalOf('.allMatches(svc).length, 3,
          reason: '定义 1 + 服务内 2 处调用');
      expect(svc.contains('currentTotal = dueTotalOf(plan);'), isTrue);
      expect(svc.contains('dueTotalOf(plan) + (fee == null'), isTrue);
      expect(screen.contains('AzLiabilityService.dueTotalOf(plan.fields)'),
          isTrue);
      // 展示层不再自己拼四项（尤其不能漏 penalty_amount）。
      expect(screen.contains("plan.money('penalty_amount')"), isFalse);
    });

    test('提前还款承接罚息，且贷款侧重算走 _periodAt', () {
      expect(svc.contains('planPenaltyCents'), isTrue);
      expect(svc.contains("'penalty_amount': _formatCents(planPenaltyCents + penaltyCents)"),
          isTrue);
      expect(svc.contains("'fee': _formatCents(planFeeCents)"), isTrue,
          reason: '原计划的本期费用也要承接，不能硬写 0');
      expect(svc.contains('承接当期罚费'), isTrue);
      final int start = svc.indexOf('Future<void> _recurrentPending(');
      final int end = svc.indexOf('  /// 【所属模块】service/ledger · 内部工具', start);
      final String body = svc.substring(start, end);
      expect(body.contains('_periodAt('), isTrue);
      expect(body.contains('isInstallment: false'), isTrue);
      expect(body.contains('termNo: _int(row[\'term_no\'])'), isTrue);
    });

    test('文档同步唯一口径与本次拍板', () {
      final String rules = rd('doc/项目规范与契约.md');
      final String draft = rd('doc/资产表结构草案.md');
      expect(rules.contains('统-18'), isTrue);
      expect(rules.contains('E25'), isTrue);
      expect(draft.contains('E25'), isTrue);
      expect(rules.contains('dueTotalOf'), isTrue);
      expect(draft.contains('dueTotalOf'), isTrue);
      // 提交号只由 git 管理：写进文档会随 rebase / 分支切换失效，一律不留在正文。
      for (final String p in <String>[
        'doc/项目规范与契约.md',
        'doc/资产表结构草案.md',
        'doc/软件设计想法.md',
      ]) {
        expect(RegExp(r'基线\s*`[0-9a-f]{6,40}`').hasMatch(rd(p)), isFalse,
            reason: p);
      }
    });
  });
}
