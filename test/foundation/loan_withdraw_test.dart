import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';
import 'package:yuan/service/ledger/az_repayment_service.dart';

import '../support/db_harness.dart';

/// 地基：贷款「撤回最后一次还款」——记录标 withdrawn 留痕、债务与账户逆运算回溯。
///
/// 三种还款形态（还本期 / 提前还款且还本期 / 提前还款不还本期）各跑一次
/// 真实往返；账户侧只补一条 adjustment 入账，不删任何流水。
void main() {
  late Database db;
  final AzDao dao = AzDao();
  late AzLiabilityService liability;
  late int accountId;
  late int liabilityId;
  late int subId;
  late Map<String, Object?> sub;

  final int now = DateTime.now().millisecondsSinceEpoch;
  const int startMs = 1704067200000; // 2024-01-01

  setUp(() async {
    db = await openTestDb();
    liability = AzLiabilityService(dao);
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
      'name': '房贷',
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
  });
  tearDown(() async => db.close());

  Future<int> firstPlan() => liability.createFirstPendingIn(
        db,
        liabilityId: liabilityId,
        subId: subId,
        isInstallment: false,
        sub: sub,
        main: <String, Object?>{'start_date': startMs},
      );

  Future<Map<String, Object?>> subRow() async =>
      (await db.query(AzDb.az_liability_loan,
          where: 'liability_id = ?', whereArgs: <Object?>[liabilityId]))
          .first;

  Future<Map<String, Object?>> mainRow() async =>
      (await db.query(AzDb.az_liabilities,
          where: 'id = ?', whereArgs: <Object?>[liabilityId]))
          .first;

  Future<Map<String, Object?>> row(int id) async =>
      (await db.query(AzDb.az_liability_loan_repay,
          where: 'id = ?', whereArgs: <Object?>[id]))
          .first;

  Future<List<Map<String, Object?>>> active() async => db.query(
        AzDb.az_liability_loan_repay,
        where: 'liability_id = ? AND state IN (?, ?)',
        whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
      );

  Future<void> expectBackToStart() async {
    expect((await subRow())['remaining_principal'], '7000.00');
    expect((await subRow())['paid_terms'], 12);
    expect((await mainRow())['total_loss'], '1400.00');
    final List<Map<String, Object?>> live = await active();
    expect(live.length, 1, reason: '运行模型：未来永远只有一条 pending');
    expect(live.first['term_no'], 13);
    // 主表状态由「唯一待还的应还日是否已过」现算（服务 `_planState` 同款判据）。
    // 用例的起始日固定为 2024-01-01，第 13 期应还日（2025-02-15）早于今天，
    // 因此这里必须是 overdue；写死 normal 只会让这条用例随日历腐烂。
    final bool duePassed =
        (live.first['due_at'] as int) < DateTime.now().millisecondsSinceEpoch;
    expect((await mainRow())['status'], duePassed ? 'overdue' : 'normal');
  }

  test('形态A：还本期撤回 → 记录留痕、克隆等价计划、债务回溯', () async {
    final int planId = await firstPlan();
    final Map<String, Object?> before = await row(planId);
    final double planPrincipal =
        double.parse(before['principal_part'] as String);
    final double planInterest =
        double.parse(before['interest_part'] as String);
    final double dueTotal = planPrincipal + planInterest;
    await liability.markPlanPaidIn(
      db,
      liabilityId: liabilityId,
      planId: planId,
      repaidAmount: dueTotal,
      repaidAt: DateTime.now(),
      repayAccountId: accountId,
    );
    expect(double.parse((await subRow())['remaining_principal'] as String),
        closeTo(7000 - planPrincipal, 0.005));
    expect(double.parse((await mainRow())['total_loss'] as String),
        closeTo(1400 + planInterest, 0.005));

    final AzWithdrawOutcome undo =
        await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
    expect(undo.repayId, planId);
    expect(undo.amount, closeTo(dueTotal, 0.005));
    expect(undo.repayAccountId, accountId);
    expect(undo.restoredRemaining, 7000);

    // 不删除记录：状态改 withdrawn，全部数值列留痕。
    final Map<String, Object?> target = await row(planId);
    expect(target['state'], 'withdrawn');
    expect(double.parse(target['repaid_amount'] as String),
        closeTo(dueTotal, 0.005));
    expect(target['repaid_at'], isNotNull);
    expect(double.parse(target['remaining_after'] as String),
        closeTo(7000 - planPrincipal, 0.005));
    expect(target['principal_part'], before['principal_part']);
    expect(target['interest_part'], before['interest_part']);
    expect(target['note'], contains('已撤回'));

    await expectBackToStart();
    final List<Map<String, Object?>> live = await active();
    expect(live.first['id'], isNot(planId), reason: '克隆一条等价计划顶上');
    expect(live.first['principal_part'], before['principal_part']);
    expect(live.first['interest_part'], before['interest_part']);
    expect(live.first['fee'], before['fee']);
    expect(live.first['due_at'], before['due_at']);
    // 还款时生成的第 14 期作废，不物理删除。
    final List<Map<String, Object?>> cancelled = await db.query(
      AzDb.az_liability_loan_repay,
      where: 'liability_id = ? AND term_no = ? AND state = ?',
      whereArgs: <Object?>[liabilityId, 14, 'cancelled'],
    );
    expect(cancelled.length, 1);
  });

  test('形态B：提前还款且先还本期撤回 → 原 auto 计划恢复、数值回溯', () async {
    final int planId = await firstPlan();
    final Map<String, Object?> before = await row(planId);
    final AzRepayOutcome out = await liability.prepayLoanIn(
      db,
      liabilityId: liabilityId,
      repaidAmount: 1000,
      repaidAt: DateTime.now(),
      repayAccountId: accountId,
      payCurrentTerm: true,
      hasPenalty: false,
    );
    expect((await row(planId))['state'], 'cancelled');
    final double planPrincipal =
        double.parse(before['principal_part'] as String);
    final double planInterest =
        double.parse(before['interest_part'] as String);
    final double after =
        7000 - planPrincipal - (1000 - planPrincipal - planInterest);
    expect(double.parse((await subRow())['remaining_principal'] as String),
        closeTo(after, 0.005));

    final AzWithdrawOutcome undo =
        await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
    expect(undo.repayId, out.repayId);
    expect(undo.amount, 1000);
    expect(undo.restoredRemaining, 7000);
    expect((await row(out.repayId))['state'], 'withdrawn');
    expect((await row(out.repayId))['repaid_amount'], '1000.00');

    await expectBackToStart();
    final List<Map<String, Object?>> live = await active();
    expect(live.first['id'], planId, reason: '原 auto 计划恢复，不新建');
    expect((await row(planId))['state'], isIn(<String>['pending', 'overdue']));
    expect((await row(planId))['principal_part'], before['principal_part'],
        reason: 'cancelled 时本息没被改过');
    final List<Map<String, Object?>> cancelled = await db.query(
      AzDb.az_liability_loan_repay,
      where: 'liability_id = ? AND term_no = ? AND state = ?',
      whereArgs: <Object?>[liabilityId, 14, 'cancelled'],
    );
    expect(cancelled.length, 1);
  });

  test('形态C：提前还款不还本期撤回 → 当期本息按生成同源公式恢复', () async {
    final int planId = await firstPlan();
    final Map<String, Object?> before = await row(planId);
    final AzRepayOutcome out = await liability.prepayLoanIn(
      db,
      liabilityId: liabilityId,
      repaidAmount: 500,
      repaidAt: DateTime.now(),
      repayAccountId: accountId,
      payCurrentTerm: false,
      hasPenalty: false,
    );
    expect((await subRow())['remaining_principal'], '6500.00');
    expect((await row(planId))['state'], isIn(<String>['pending', 'overdue']));

    final AzWithdrawOutcome undo =
        await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
    expect(undo.repayId, out.repayId);
    expect(undo.restoredRemaining, 7000);
    expect(undo.restoredPlanId, isNull, reason: '不新建计划，只恢复当期本息');
    expect((await row(out.repayId))['state'], 'withdrawn');

    await expectBackToStart();
    final Map<String, Object?> restored = await row(planId);
    expect(restored['principal_part'], before['principal_part']);
    expect(restored['interest_part'], before['interest_part']);
    expect(restored['fee'], before['fee']);
    final List<Map<String, Object?>> all = await db.query(
      AzDb.az_liability_loan_repay,
      where: 'liability_id = ?',
      whereArgs: <Object?>[liabilityId],
    );
    expect(all.length, 2, reason: '原计划 + 被撤回的 user 记录，零删除');
  });

  test('只撤最后一次：连续两笔还款后逐笔回溯', () async {
    final int planId = await firstPlan();
    final Map<String, Object?> firstPlanRow = await row(planId);
    final double firstPrincipal =
        double.parse(firstPlanRow['principal_part'] as String);
    final double firstInterest =
        double.parse(firstPlanRow['interest_part'] as String);
    await liability.markPlanPaidIn(
      db,
      liabilityId: liabilityId,
      planId: planId,
      repaidAmount: firstPrincipal + firstInterest,
      repaidAt: DateTime.fromMillisecondsSinceEpoch(now - 100000),
      repayAccountId: accountId,
    );
    final List<Map<String, Object?>> second = await active();
    final AzRepayOutcome out = await liability.prepayLoanIn(
      db,
      liabilityId: liabilityId,
      repaidAmount: 300,
      repaidAt: DateTime.now(),
      repayAccountId: accountId,
      payCurrentTerm: false,
      hasPenalty: false,
    );
    expect(second.length, 1);

    // 第一次撤回的必须是最后一次（user 提前还款那笔）。
    final AzWithdrawOutcome first =
        await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
    expect(first.repayId, out.repayId);
    expect(first.restoredRemaining, closeTo(7000 - firstPrincipal, 0.005));
    expect((await row(out.repayId))['state'], 'withdrawn');
    // 更早那笔仍是 paid，可继续撤回。
    final AzWithdrawOutcome secondUndo =
        await liability.withdrawLastRepayIn(db, liabilityId: liabilityId);
    expect(secondUndo.repayId, planId);
    expect(secondUndo.restoredRemaining, 7000);
    await expectBackToStart();
    await expectLater(
      liability.withdrawLastRepayIn(db, liabilityId: liabilityId),
      throwsStateError,
    );
  });

  test('无可撤回记录时明确拒绝', () async {
    await firstPlan();
    await expectLater(
      liability.withdrawLastRepayIn(db, liabilityId: liabilityId),
      throwsStateError,
    );
  });

  test('编排层：账户侧只补一条 adjustment 入账，余额回溯、流水不删', () async {
    final int planId = await firstPlan();
    final UnitOfWork uow = UnitOfWork(db);
    final AzController catalog = AzController(db, dao);
    final AzWriteController write = AzWriteController(
      db,
      dao,
      catalog,
      uow: uow,
      lifecycle: LifecycleService(azDao: dao),
      uniqueness: const UniquenessService(),
    );
    final AzRepaymentService service = AzRepaymentService(
      uow: uow,
      azWrite: write,
      ledger: AccountLedger(AccountEntryDao()),
    );
    // 先走真实编排：债务还款 + 账户出账。
    await service.repayLoanInstallment(
      liabilityId: liabilityId,
      planId: planId,
      amount: 235,
      repaidAt: DateTime.now(),
      repayAccountId: accountId,
    );
    final List<Map<String, Object?>> entriesBefore = await db.query(
      AccountDb.entriesTable,
      where: 'account_id = ?',
      whereArgs: <Object?>[accountId],
    );
    expect(entriesBefore.length, 1);
    expect(entriesBefore.first['entry_type'], 'credit_repay');
    expect((await db.query(AccountDb.accountsTable)).first['balance'],
        '99765.00');

    final AzWithdrawOutcome undo =
        await service.withdrawLastRepay(liabilityId: liabilityId);
    expect(undo.repayId, planId);
    expect(undo.amount, 235);
    final List<Map<String, Object?>> entries = await db.query(
      AccountDb.entriesTable,
      where: 'account_id = ?',
      whereArgs: <Object?>[accountId],
      orderBy: 'id ASC',
    );
    expect(entries.length, 2, reason: 'append-only，原出账保留');
    expect(entries.first['entry_type'], 'credit_repay');
    expect(entries.last['entry_type'], 'adjustment');
    expect(entries.last['direction'], 'in');
    expect(entries.last['amount'], '235.00');
    expect(entries.last['ref_type'], 'liability_repay_withdraw');
    expect(entries.last['ref_id'], planId);
    expect((entries.last['reason'] as String).trim().isNotEmpty, isTrue,
        reason: 'adjustment 的跨列 CHECK 要求 reason 非空');
    expect((await db.query(AccountDb.accountsTable)).first['balance'],
        '100000.00', reason: '余额回到还款前');
    await expectBackToStart();
  });

  test('静态契约：状态、策略、标签、弹层与文档口径一致', () {
    final String svc = File('lib/service/ledger/az_liability_service.dart')
        .readAsStringSync();
    final String orchestration =
        File('lib/service/ledger/az_repayment_service.dart')
            .readAsStringSync();
    final String policy = File('lib/service/ledger/az_type_policy.dart')
        .readAsStringSync();
    final String schema =
        File('lib/database/ledger/az_schema.dart').readAsStringSync();
    final String labels = File(
            'lib/screens/ledger/liability_detail/az_liability_detail_shared.dart')
        .readAsStringSync();
    final String sheet =
        File('lib/screens/ledger/az_sheets/az_withdraw_sheet.dart')
            .readAsStringSync();
    final String docs = File('doc/项目规范与契约.md').readAsStringSync();

    expect(svc.contains('Future<AzWithdrawOutcome> withdrawLastRepayIn('), isTrue);
    expect(svc.contains("'state': 'withdrawn'"), isTrue);
    // 源码检出的换行符随平台变化（Windows 是 CRLF），这里忽略空白与换行匹配。
    expect(
      RegExp(r"_floor2\(\s*_num\(target\['remaining_after'\]\)\s*\+")
          .hasMatch(svc),
      isTrue,
      reason: '构-7 一值三用的逆运算',
    );
    expect(svc.contains("'state': 'cancelled'"), isTrue);
    expect(svc.contains('_periodAt('), isTrue);
    expect(orchestration.contains('AccountEntryType.adjustment'), isTrue);
    expect(orchestration.contains("refType: 'liability_repay_withdraw'"), isTrue);
    expect(orchestration.contains('RecordSource.auto'), isTrue);
    // 只给贷款登记 withdraw，分期不动。
    final int loan = policy.indexOf('static const AzTypePolicy _loan =');
    final int installment =
        policy.indexOf('static const AzTypePolicy _installment =', loan);
    expect(policy.substring(loan, installment).contains("'withdraw'"), isTrue);
    expect(policy.substring(installment).contains("'withdraw'"), isFalse);
    expect(labels.contains("'withdrawn' => '已撤回'"), isTrue);
    expect(schema.contains("'cancelled', 'withdrawn']"), isTrue);
    expect(sheet.contains('撤回最后一次还款'), isTrue);
    expect(sheet.contains('不删除'), isTrue);
    expect(docs.contains('统-16'), isTrue);
    expect(docs.contains('IF-Z25') || docs.contains('withdrawLastRepayIn'),
        isTrue);
  });
}
