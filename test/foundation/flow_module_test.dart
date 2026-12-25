import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yuan/database/account/account_dao.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/image_transaction.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/flow/flow_catalog.dart';
import 'package:yuan/service/flow/flow_query_facade.dart';
import 'package:yuan/service/flow/flow_reimburse_service.dart';
import 'package:yuan/service/flow/flow_write_controller.dart';
import 'package:yuan/service/image/image_service.dart';
import 'package:yuan/utils/money.dart';

import '../support/account_fixtures.dart';
import '../support/db_harness.dart';

/// 收支模块地基：建表 / 记一笔 / 删除真撤销 / 统计拆解 / 周日记录。
/// 与生产同一份模块清单建表（openTestDb 已含 FlowDb），不 mock DAO。
void main() {
  late Database db;
  late FlowDao dao;
  late FlowQueryFacade queries;
  late FlowCatalog catalog;
  late FlowWriteController write;
  late FlowReimburseService reimburse;
  late AccountController accounts;

  final DateTime today = DateTime(2026, 12, 23, 10);

  Future<int> categoryId(String kind) async {
    final List<Map<String, Object?>> rows = await db.query(
      'categories',
      columns: <String>['id'],
      where: 'kind = ?',
      whereArgs: <Object?>[kind],
      limit: 1,
    );
    return rows.first['id'] as int;
  }

  FlowRecordDraft draft({
    required FlowKind kind,
    required double amount,
    required int category,
    required int account,
    DateTime? at,
    FlowReimburseState reimburse = FlowReimburseState.none,
  }) =>
      FlowRecordDraft(
        kind: kind,
        amount: amount,
        categoryId: category,
        accountId: account,
        occurredAt: at ?? today,
        reimburseState: reimburse,
      );

  Future<int> expenseId() async => write.recordExpense(
        draft(
          kind: FlowKind.expense,
          amount: 18.6,
          category: await categoryId('expense'),
          account: 1,
        ),
      );

  setUp(() async {
    db = await openTestDb();
    final AccountDao accountDao = AccountDao();
    final AccountEntryDao entryDao = AccountEntryDao();
    final UnitOfWork uow = UnitOfWork(db);
    final AccountLedger ledger = AccountLedger(entryDao);
    accounts = AccountController(db, accountDao, entryDao, uow: uow);
    await accounts.load();
    dao = const FlowDao();
    queries = FlowQueryFacade(dao: dao);
    catalog = FlowCatalog(db, dao, queries);
    write = FlowWriteController(
      uow: uow,
      dao: dao,
      catalog: catalog,
      ledger: ledger,
      accountController: accounts,
      imageTx: ImageTransaction(uow, ImageService.instance),
    );
    reimburse = FlowReimburseService(uow: uow, dao: dao, catalog: catalog);
  });
  tearDown(() async => db.close());

  test('flow_records 建齐 + 4 个索引 + 金额恒正 CHECK', () async {
    final List<Map<String, Object?>> tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'flow_records'",
    );
    expect(tables.length, 1);
    final List<Map<String, Object?>> indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_flow_records%'",
    );
    expect(indexes.length, 4);
    await expectThrows<DatabaseException>(
      () => db.insert('flow_records', <String, Object?>{
            'kind': 'expense',
            'amount': '0',
            'category_id': 1,
            'account_id': 1,
            'occurred_at': 1,
            'created_at': 1,
            'updated_at': 1,
          }),
    );
  });

  test('记支出：单据 + 一条 expense 流水同事务、ref_id 对齐、余额减', () async {
    await insertAccountRow(db, name: '工资卡');
    final int id = await expenseId();
    final FlowRecord? record = await dao.byId(db, id);
    expect(record, isNotNull);
    expect(record!.kind, FlowKind.expense);
    expect(record.settleEntryType, 'expense');
    expect(record.amountCents, Money.centsOf(18.6));
    final List<Map<String, Object?>> entries = await db.query(
      AccountDb.entriesTable,
      where: 'ref_type = ? AND ref_id = ?',
      whereArgs: <Object?>['expense', id],
    );
    expect(entries.length, 1);
    expect(entries.first['entry_type'], 'expense');
    expect(Money.centsOfText(entries.first['amount']), record.amountCents);
    expect(await rawBalanceOf(db, 1), '-18.60');

    final FlowHomeSnapshot snap =
        await queries.homeSnapshot(db, today: today);
    expect(snap.month.expenseCents, Money.centsOf(18.6));
    expect(snap.month.expenseGap, 0, reason: '拆解合计与流水合计对齐（F12）');
  });

  test('记收入：余额加、收入拆解与流水合计对齐', () async {
    await insertAccountRow(db, name: '工资卡');
    final int id = await write.recordIncome(
      draft(
        kind: FlowKind.income,
        amount: 8000,
        category: await categoryId('income'),
        account: 1,
      ),
    );
    final FlowRecord? record = await dao.byId(db, id);
    expect(record!.settleEntryType, 'income');
    expect(await rawBalanceOf(db, 1), '8000.00');
    final stats = await queries.statsByCategory(
      db,
      kind: FlowKind.income,
      from: FlowQueryFacade.monthStartOf(today),
      to: FlowQueryFacade.monthEndOf(today),
    );
    expect(stats.gapCents, 0, reason: 'IF-F05 返回时与流水合计对齐');
    final FlowIncomeStats income = await queries.incomeStats(db, today: today);
    expect(income.flowTotalCents, Money.centsOf(8000));
    expect(income.gapCents, 0);
  });

  test('信用卡消费：credit_spend 不计支出统计、本期消费额联动', () async {
    await insertAccountRow(
      db,
      kind: AccountKind.credit,
      type: AccountType.creditCard,
      name: '信用卡',
    );
    final int id = await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 200,
        category: await categoryId('expense'),
        account: 1,
      ),
    );
    final FlowRecord? record = await dao.byId(db, id);
    expect(record!.settleEntryType, 'credit_spend');
    expect(record.countableExpense, isFalse);
    final List<Map<String, Object?>> credit =
        await db.query(AccountDb.creditTable);
    expect(Money.centsOfText(credit.first['current_period_spent']),
        Money.centsOf(200));
    final FlowHomeSnapshot snap =
        await queries.homeSnapshot(db, today: today);
    expect(snap.month.expenseCents, 0, reason: 'F9-b 消费当天不计支出');
    expect(snap.month.expenseGap, 0);
    expect(snap.expenseWeek.totalCents, 0);
    final FlowDayGroup todayGroup = snap.expenseDays.first;
    expect(todayGroup.records.length, 1,
        reason: '单据仍展示在当日明细里，只是不进总额');
    expect(todayGroup.totalCents, 0);
    expect(snap.incomeDays.first.totalCents, 0,
        reason: '收入侧不出现支出单据');
  });

  test('删除是真撤销：单据/流水物理消失、余额回滚、无冲正记录', () async {
    await insertAccountRow(db, name: '工资卡');
    final int id = await expenseId();
    await write.recordIncome(
      draft(
        kind: FlowKind.income,
        amount: 100,
        category: await categoryId('income'),
        account: 1,
        at: today.add(const Duration(hours: 2)),
      ),
    );
    expect(await rawBalanceOf(db, 1), '81.40');
    await write.deleteRecord(id);
    expect(await dao.byId(db, id), isNull);
    final List<Map<String, Object?>> entries = await db.query(
      AccountDb.entriesTable,
      where: 'ref_type = ? AND ref_id = ?',
      whereArgs: <Object?>['expense', id],
    );
    expect(entries.isEmpty, isTrue);
    final List<Map<String, Object?>> adjustment = await db.query(
      AccountDb.entriesTable,
      where: 'entry_type = ?',
      whereArgs: <Object?>['adjustment'],
    );
    expect(adjustment.isEmpty, isTrue, reason: 'F13 不写 adjustment 冲正');
    expect(await rawBalanceOf(db, 1), '100.00');
    // 后一笔的时点快照跟着平移，逐笔链仍自洽。
    final List<Map<String, Object?>> later = await db.query(
      AccountDb.entriesTable,
      columns: <String>['balance_after'],
      where: 'entry_type = ?',
      whereArgs: <Object?>['income'],
    );
    expect(Money.centsOfText(later.first['balance_after']),
        Money.centsOf(100));
  });

  test('两侧周 / 日记录各自成套：按 occurred_at 归属、空日照样有 0 卡',
      () async {
    await insertAccountRow(db, name: '工资卡');
    final DateTime monday = FlowQueryFacade.weekStartOf(today);
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 12,
        category: await categoryId('expense'),
        account: 1,
        at: monday.add(const Duration(hours: 1)),
      ),
    );
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 30,
        category: await categoryId('expense'),
        account: 1,
        at: today,
      ),
    );
    await write.recordIncome(
      draft(
        kind: FlowKind.income,
        amount: 500,
        category: await categoryId('income'),
        account: 1,
        at: today,
      ),
    );
    final FlowHomeSnapshot snap =
        await queries.homeSnapshot(db, today: today);

    // 支出侧：周一 12、周三 30（2026-12-23 是周三）。
    final FlowWeekSummary expenseWeek = snap.expenseWeek;
    expect(expenseWeek.kind, FlowKind.expense);
    expect(expenseWeek.cents[0], Money.centsOf(12));
    expect(expenseWeek.cents[2], Money.centsOf(30));
    expect(expenseWeek.totalCents, Money.centsOf(42));
    expect(expenseWeek.title, '本周支出');
    expect(expenseWeek.values[2], 30);

    // 收入侧：只装收入单，不与支出侧相加、不互相补位。
    final FlowWeekSummary incomeWeek = snap.incomeWeek;
    expect(incomeWeek.kind, FlowKind.income);
    expect(incomeWeek.cents[0], 0);
    expect(incomeWeek.cents[2], Money.centsOf(500));
    expect(incomeWeek.totalCents, Money.centsOf(500));
    expect(incomeWeek.title, '本周收入');

    final List<FlowDayGroup> expenseDays = snap.daysOf(FlowKind.expense);
    final List<FlowDayGroup> incomeDays = snap.daysOf(FlowKind.income);
    // 今天是 12/23：窗口 = 12/1 ~ 12/23，共 23 项，且首项今天、末项 12/1。
    expect(expenseDays.length, 23);
    expect(incomeDays.length, 23);
    expect(expenseDays.first.date, DateTime(2026, 12, 23));
    expect(expenseDays.last.date, DateTime(2026, 12, 1));
    expect(incomeDays.first.date, DateTime(2026, 12, 23));
    expect(incomeDays.last.date, DateTime(2026, 12, 1));
    for (final FlowDayGroup g in expenseDays) {
      expect(g.date.month, 12, reason: '不出现上月日期');
    }
    expect(expenseDays.first.kind, FlowKind.expense);
    expect(expenseDays.first.totalLabel, '支');
    expect(expenseDays.first.totalCents, Money.centsOf(30));
    expect(expenseDays.first.records.length, 1);
    expect(expenseDays.first.records.first.kind, FlowKind.expense);
    expect(incomeDays.first.kind, FlowKind.income);
    expect(incomeDays.first.totalLabel, '收');
    expect(incomeDays.first.totalCents, Money.centsOf(500));
    expect(incomeDays.first.records.length, 1);
    expect(incomeDays.first.records.first.kind, FlowKind.income);
    // 空日两侧都各有一张 0 卡，总额由 Money 口径给出，不写负数。
    expect(expenseDays.last.records.isEmpty, isTrue);
    expect(expenseDays.last.total, 0);
    expect(incomeDays.last.records.isEmpty, isTrue);
    expect(incomeDays.last.total, 0);
  });

  test('首页只展示当月已生成的记录：上月与未来日期都不进日 / 周 / 月',
      () async {
    await insertAccountRow(db, name: '工资卡');
    final int catExpense = await categoryId('expense');
    final int catIncome = await categoryId('income');
    // 上月最后一天（11/30）：之前的记录，不展示。
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 88,
        category: catExpense,
        account: 1,
        at: DateTime(2026, 11, 30, 9),
      ),
    );
    await write.recordIncome(
      draft(
        kind: FlowKind.income,
        amount: 99,
        category: catIncome,
        account: 1,
        at: DateTime(2026, 11, 30, 9),
      ),
    );
    // 本月剩余日（12/30）：还没生成，不进首页。
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 77,
        category: catExpense,
        account: 1,
        at: DateTime(2026, 12, 30, 9),
      ),
    );
    // 当月已生成：1 号与今天各一笔。
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 10,
        category: catExpense,
        account: 1,
        at: DateTime(2026, 12, 1, 9),
      ),
    );
    await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 20,
        category: catExpense,
        account: 1,
        at: DateTime(2026, 12, 23, 9),
      ),
    );

    final FlowHomeSnapshot snap =
        await queries.homeSnapshot(db, today: today);
    // 月汇总只累计 12/1 ~ 12/23 已生成的 30 元，且与流水口径对齐。
    expect(snap.month.expenseCents, Money.centsOf(30));
    expect(snap.month.expenseGap, 0);
    expect(snap.month.incomeCents, 0);
    expect(snap.month.incomeGap, 0);
    // Hero 卡三个数字直接取 month：月支出 30、月收入 0、本月结余 -30；
    // 上月 88/99 与未来 77 都不进本月口径（不是最近 30 天滚动）。
    expect(snap.month.expense, 30);
    expect(snap.month.income, 0);
    expect(snap.month.balance, -30);
    // 周记录仍 7 格，跨到上月的格为 0，不因上月单据而出现数字。
    expect(snap.expenseWeek.cents[2], Money.centsOf(20));
    expect(snap.expenseWeek.totalCents, Money.centsOf(20));
    expect(snap.incomeWeek.totalCents, 0);
    // 两侧各 23 项（12/1 ~ 12/23），首项今天、末项 12/1。
    final List<FlowDayGroup> expenseDays = snap.daysOf(FlowKind.expense);
    final List<FlowDayGroup> incomeDays = snap.daysOf(FlowKind.income);
    expect(expenseDays.length, 23);
    expect(incomeDays.length, 23);
    expect(expenseDays.first.date, DateTime(2026, 12, 23));
    expect(expenseDays.last.date, DateTime(2026, 12, 1));
    expect(expenseDays.first.totalCents, Money.centsOf(20));
    expect(expenseDays.last.totalCents, Money.centsOf(10));
    expect(incomeDays.every((FlowDayGroup g) => g.totalCents == 0), isTrue);
    // 上月 88 / 99 与未来 77 都不出现在任何一日的逐笔里。
    final List<int> allIds = <int>[
      for (final FlowDayGroup g in <FlowDayGroup>[...expenseDays, ...incomeDays])
        for (final FlowRecord r in g.records) r.id ?? -1,
    ];
    expect(allIds.length, 2, reason: '只有 12/1 与 12/23 两笔支出');
    expect(expenseDays.first.records.first.amount, 20);
    expect(expenseDays.last.records.first.amount, 10);
  });

  test('报销销账：pending→settled、冲减单不计收入、引用随删清空', () async {
    await insertAccountRow(db, name: '工资卡');
    final int expense = await write.recordExpense(
      draft(
        kind: FlowKind.expense,
        amount: 50,
        category: await categoryId('expense'),
        account: 1,
        reimburse: FlowReimburseState.pending,
      ),
    );
    final pending = await queries.reimbursementPending(db);
    expect(pending.records.length, 1);
    expect(pending.totalCents, Money.centsOf(50));
    final int offset = await reimburse.settleReimbursement(
      expenseRecordId: expense,
      accountId: 1,
    );
    final FlowRecord? off = await dao.byId(db, offset);
    expect(off!.reimburseOf, expense);
    expect(off.countableIncome, isFalse);
    expect((await dao.byId(db, expense))!.reimburseState,
        FlowReimburseState.settled);
    final FlowIncomeStats income = await queries.incomeStats(db, today: today);
    expect(income.recordTotalCents, 0, reason: '冲减不计收入统计（F10-a）');
    // 删掉被指向的支出单：销账关系随单据消失，留痕单金额与流水不动。
    await write.deleteRecord(expense);
    expect((await dao.byId(db, offset))!.reimburseOf, isNull);
  });
}
