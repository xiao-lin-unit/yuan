import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/utils/money.dart';

/// 月汇总（原型顶部风景卡：月支出 / 月收入 / 本月结余）。
/// 口径为当月 1 日 ~ 今天已生成的记录，不含上月与未来日期。
class FlowMonthSummary {
  const FlowMonthSummary({
    required this.expenseCents,
    required this.incomeCents,
    required this.expenseFlowCents,
    required this.incomeFlowCents,
  });

  final int expenseCents;
  final int incomeCents;
  final int expenseFlowCents;
  final int incomeFlowCents;

  double get expense => Money.toYuan(expenseCents);
  double get income => Money.toYuan(incomeCents);
  double get balance => Money.toYuan(incomeCents - expenseCents);

  /// 单据拆解与流水合计的差额（分）：非 0 只提示核对，不自动改数（F12）。
  int get expenseGap => expenseCents - expenseFlowCents;
  int get incomeGap => incomeCents - incomeFlowCents;
}

/// 一周记录：本周一~周日 7 个桶，按「支出 / 收入」一侧单独成卡。
class FlowWeekSummary {
  const FlowWeekSummary({required this.kind, required this.cents});

  final FlowKind kind;

  /// 7 格整数分；展示层只做单位换算，不在这里累加口径。
  final List<int> cents;

  int get totalCents =>
      cents.fold<int>(0, (int a, int b) => a + b);
  double get total => Money.toYuan(totalCents);
  List<double> get values =>
      cents.map((int c) => Money.toYuan(c)).toList(growable: false);

  String get title => kind == FlowKind.expense ? '本周支出' : '本周收入';
}

/// 一天的「日记录」= 列表里的一项，只装一侧（支出或收入）的当日单据。
/// 总额只累加可计单据；信用卡消费 / 报销冲减单照样展示在 [records] 里，
/// 但不进 [totalCents]（F9-b / F10-a）。
class FlowDayGroup {
  const FlowDayGroup({
    required this.date,
    required this.kind,
    required this.totalCents,
    required this.records,
  });

  final DateTime date;
  final FlowKind kind;
  final int totalCents;
  final List<FlowRecord> records;

  double get total => Money.toYuan(totalCents);

  /// 卡头右侧的「支:」/「收:」文案，由侧决定，页面不自己拼。
  String get totalLabel => kind == FlowKind.expense ? '支' : '收';
}

/// 收支首页一次性快照：支出 / 收入两本账的周记录与日记录各自成套，
/// 页面按分段切换只取一侧，不混算、不相加（统-4 / 统-8）。
/// 日记录窗口恒为当月 1 日 ~ 今天倒序，之前的记录不展示。
class FlowHomeSnapshot {
  const FlowHomeSnapshot({
    required this.month,
    required this.expenseWeek,
    required this.incomeWeek,
    required this.expenseDays,
    required this.incomeDays,
    required this.pending,
  });

  final FlowMonthSummary month;
  final FlowWeekSummary expenseWeek;
  final FlowWeekSummary incomeWeek;
  final List<FlowDayGroup> expenseDays;
  final List<FlowDayGroup> incomeDays;
  final List<FlowRecord> pending;

  FlowWeekSummary weekOf(FlowKind kind) =>
      kind == FlowKind.expense ? expenseWeek : incomeWeek;

  List<FlowDayGroup> daysOf(FlowKind kind) =>
      kind == FlowKind.expense ? expenseDays : incomeDays;
}

/// 品类拆解的一行（花在哪最多 / 挣得最多是哪类）。
class FlowCategoryStat {
  const FlowCategoryStat({
    required this.categoryId,
    required this.name,
    required this.cents,
    this.necessity = CategoryNecessity.unset,
    this.stability = CategoryStability.unset,
  });

  final int categoryId;
  final String name;
  final int cents;
  final CategoryNecessity necessity;
  final CategoryStability stability;

  double get amount => Money.toYuan(cents);
}

/// 收入统计（IF-F06）：流水合计与单据拆解两条口径并排，不相加（F12）。
class FlowIncomeStats {
  const FlowIncomeStats({
    required this.flowTotalCents,
    required this.recordTotalCents,
    required this.lastMonthFlowCents,
    required this.weekCents,
    required this.dailyCents,
  });

  /// 本月 `entry_type='income'` 流水合计（分）。
  final int flowTotalCents;

  /// 本月可计收入单据拆解合计（分）。
  final int recordTotalCents;

  /// 上月收入流水合计（分），供环比展示；不做趋势推演。
  final int lastMonthFlowCents;

  /// 本周一~周日的收入桶（分）；展示归分析模块。
  final List<int> weekCents;

  /// 本月 1 日~今天的每日桶（分）。
  final List<int> dailyCents;

  /// 差额非 0 只提示核对、不自动改数（F12）。
  int get gapCents => recordTotalCents - flowTotalCents;

  double get flowTotal => Money.toYuan(flowTotalCents);
  double get recordTotal => Money.toYuan(recordTotalCents);
}

/// 收支模块读库门面。
/// 【所属模块】service/flow · 查询
/// 【实现功能】按《收支表结构草案》F11 / F12 / F14 提供首页快照、品类拆解、待报销清单、单据详情与最近使用；三个统计视图仍归账户侧 QueryFacade。
/// 【使用限制】只读，不得写库；第一参数收 DatabaseExecutor；金额全部按 Money 的 int 分累加；信用卡消费单据不计进支出总额（F9-b）；报销冲减单不计收入统计（F10-a）。
/// 【入参与结果】构造收 FlowDao；方法首参必填 db，today / bookId 可选；返回快照 / 记录列表 / 拆解列表，调用方必须 await。
/// 【异常与调用方处理】表未建 / SQL 异常原样上抛；调用方需自行 try/catch 并给页面错误态，不得回退成 0 冒充真实统计。
class FlowQueryFacade {
  const FlowQueryFacade({required this.dao});

  final FlowDao dao;

  /// 本月 1 日 00:00（自然月口径，与原型「月支出 / 月收入」一致）。
  static DateTime monthStartOf(DateTime day) => DateTime(day.year, day.month, 1);

  static DateTime monthEndOf(DateTime day) =>
      DateTime(day.year, day.month + 1, 1);

  /// 本周一 00:00（周一为首日，与原型「周一 ~ 周日」一致）。
  static DateTime weekStartOf(DateTime day) {
    final DateTime d = DateTime(day.year, day.month, day.day);
    return d.subtract(Duration(days: d.weekday - 1));
  }

  static DateTime dayStartOf(DateTime day) =>
      DateTime(day.year, day.month, day.day);

  /// 首页快照（一次读库，页面纯展示）。
  ///
  /// 工作逻辑：① 只读**当月 1 日 ~ 今天 24:00** 已生成的单据（上月与
  /// 未来日期都不进首页）；② 按 settle_entry_type 分出可计支出 / 可计收入，
  /// 整数分累加；③ 同时按流水筛同口径合计做对齐校验（只提示不自动改数）；
  /// ④ 本周 7 格按 occurred_at 分**两侧**各自归属（跨到上月的那几格天然为 0）；
  /// ⑤ 日记录按「当月 1 日 ~ 今天」逐日倒序生成两侧，含无记录的空日；
  /// ⑥ 待报销清单单独查。两侧周 / 日数据互不相加、互不补位。
  Future<FlowHomeSnapshot> homeSnapshot(
    DatabaseExecutor db, {
    DateTime? today,
    String bookId = 'default',
  }) async {
    final DateTime now = today ?? DateTime.now();
    final DateTime day0 = dayStartOf(now);
    final DateTime mStart = monthStartOf(now);
    final int mFrom = mStart.millisecondsSinceEpoch;
    final DateTime wStart = weekStartOf(now);
    // 首页窗口 = 当月 1 日 00:00 ~ 今天 24:00：之前的记录不展示，
    // 也不把未来日期（含本月剩余日）读进来充数。
    final int dayTo = day0.add(const Duration(days: 1)).millisecondsSinceEpoch;
    final List<FlowRecord> rows =
        await dao.listRange(db, mFrom, dayTo, bookId: bookId);
    final List<FlowRecord> pending = await dao.reimbursementPending(db);

    int monthExpense = 0;
    int monthIncome = 0;
    for (final FlowRecord r in rows) {
      final int at = r.occurredAt.millisecondsSinceEpoch;
      if (at < mFrom || at >= dayTo) continue;
      if (r.countableExpense) monthExpense += r.amountCents;
      if (r.countableIncome) monthIncome += r.amountCents;
    }

    // 流水合计与单据同一窗口，避免「单据只到今天、流水算到月底」的假差额。
    final (int, int) flowTotals = await _flowTotals(db, mFrom, dayTo, bookId);

    final List<int> weekExpense = List<int>.filled(7, 0);
    final List<int> weekIncome = List<int>.filled(7, 0);
    for (final FlowRecord r in rows) {
      final bool expense = r.countableExpense;
      final bool income = r.countableIncome;
      if (!expense && !income) continue;
      final int idx = r.occurredAt.difference(wStart).inDays;
      if (idx < 0 || idx >= 7) continue;
      if (expense) weekExpense[idx] += r.amountCents;
      if (income) weekIncome[idx] += r.amountCents;
    }

    // 每一日 = 列表里的一项；支出 / 收入各一套，互不混装。
    // day0.day 正是「当月 1 日到今天」的天数：今天 25 号 → 25 项，
    // 倒序第一项是今天、最后一项是 1 号，不会出现上月任何一天。
    final int dayCount = day0.day;
    final List<FlowDayGroup> expenseDays = <FlowDayGroup>[];
    final List<FlowDayGroup> incomeDays = <FlowDayGroup>[];
    for (int i = 0; i < dayCount; i++) {
      final DateTime d = day0.subtract(Duration(days: i));
      final int start = d.millisecondsSinceEpoch;
      final int end = d.add(const Duration(days: 1)).millisecondsSinceEpoch;
      final List<FlowRecord> inDay = rows.where((FlowRecord r) {
        final int at = r.occurredAt.millisecondsSinceEpoch;
        return at >= start && at < end;
      }).toList(growable: false);
      for (final FlowKind kind in FlowKind.values) {
        final bool expense = kind == FlowKind.expense;
        final List<FlowRecord> side = inDay
            .where((FlowRecord r) => r.kind == kind)
            .toList(growable: false);
        int total = 0;
        for (final FlowRecord r in side) {
          if (expense ? r.countableExpense : r.countableIncome) {
            total += r.amountCents;
          }
        }
        (expense ? expenseDays : incomeDays).add(FlowDayGroup(
          date: d,
          kind: kind,
          totalCents: total,
          records: side,
        ));
      }
    }

    return FlowHomeSnapshot(
      month: FlowMonthSummary(
        expenseCents: monthExpense,
        incomeCents: monthIncome,
        expenseFlowCents: flowTotals.$1,
        incomeFlowCents: flowTotals.$2,
      ),
      expenseWeek: FlowWeekSummary(
        kind: FlowKind.expense,
        cents: List<int>.unmodifiable(weekExpense),
      ),
      incomeWeek: FlowWeekSummary(
        kind: FlowKind.income,
        cents: List<int>.unmodifiable(weekIncome),
      ),
      expenseDays: List<FlowDayGroup>.unmodifiable(expenseDays),
      incomeDays: List<FlowDayGroup>.unmodifiable(incomeDays),
      pending: pending,
    );
  }

  /// 与单据拆解对齐的流水合计（消费类 / 收入类），只按流水筛、不依赖 ref_type。
  Future<(int, int)> _flowTotals(
    DatabaseExecutor db,
    int from,
    int to,
    String bookId,
  ) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT entry_type AS entry_type, amount AS amount '
      'FROM ${AccountDb.entriesTable} '
      'WHERE book_id = ? AND occurred_at >= ? AND occurred_at < ? '
      "AND entry_type IN ('expense','income')",
      <Object?>[bookId, from, to],
    );
    int expense = 0;
    int income = 0;
    for (final Map<String, Object?> r in rows) {
      final int cents = Money.centsOfText(r['amount']);
      if (r['entry_type'] == 'expense') {
        expense += cents;
      } else {
        income += cents;
      }
    }
    return (expense, income);
  }

  /// IF-F05 品类拆解：只取可计单据按 category_id 聚合，JOIN 分类取语义
  /// 标记；返回时与 `QueryFacade` 的流水合计对齐（差额非 0 只提示核对，
  /// 不自动改数，F12），拆解结果不回写、不落表、不进三个视图。
  Future<({List<FlowCategoryStat> items, int flowTotalCents, int gapCents})>
      statsByCategory(
    DatabaseExecutor db, {
    required FlowKind kind,
    DateTime? from,
    DateTime? to,
    String bookId = 'default',
  }) async {
    final DateTime now = DateTime.now();
    final int fromMs = (from ?? monthStartOf(now)).millisecondsSinceEpoch;
    final int toMs = (to ?? monthEndOf(now)).millisecondsSinceEpoch;
    final List<FlowRecord> rows =
        await dao.listRange(db, fromMs, toMs, bookId: bookId);
    final Map<int, int> sums = <int, int>{};
    for (final FlowRecord r in rows) {
      if (r.kind != kind) continue;
      if (!(kind == FlowKind.expense ? r.countableExpense : r.countableIncome)) {
        continue;
      }
      sums[r.categoryId] = (sums[r.categoryId] ?? 0) + r.amountCents;
    }
    final List<FlowCategoryStat> out = <FlowCategoryStat>[];
    for (final MapEntry<int, int> e in sums.entries) {
      final List<Map<String, Object?>> cats = await db.query(
        'categories',
        columns: <String>['name', 'necessity', 'stability'],
        where: 'id = ?',
        whereArgs: <Object?>[e.key],
        limit: 1,
      );
      final Map<String, Object?> c =
          cats.isEmpty ? <String, Object?>{} : cats.first;
      out.add(FlowCategoryStat(
        categoryId: e.key,
        name: (c['name'] as String?) ?? '未分类',
        cents: e.value,
        necessity: CategoryNecessity.fromDb(c['necessity'] as String?),
        stability: CategoryStability.fromDb(c['stability'] as String?),
      ));
    }
    out.sort((FlowCategoryStat a, FlowCategoryStat b) => b.cents.compareTo(a.cents));
    final (int, int) totals = await _flowTotals(db, fromMs, toMs, bookId);
    final int flowTotal =
        kind == FlowKind.expense ? totals.$1 : totals.$2;
    final int sum =
        out.fold<int>(0, (int a, FlowCategoryStat b) => a + b.cents);
    return (
      items: List<FlowCategoryStat>.unmodifiable(out),
      flowTotalCents: flowTotal,
      gapCents: sum - flowTotal,
    );
  }

  /// IF-F06 收入统计：本月 / 上周 / 每日按 `entry_type='income'` 流水分桶，
  /// 与 `settle_entry_type='income'` 且非冲减单的单据拆解两条口径并排对齐；
  /// 不落表、不与三个视图或 total_loss 相加（F10-a / F12 / 统-8）。
  Future<FlowIncomeStats> incomeStats(
    DatabaseExecutor db, {
    DateTime? today,
    String bookId = 'default',
  }) async {
    final DateTime now = today ?? DateTime.now();
    final DateTime day0 = dayStartOf(now);
    final int mFrom = monthStartOf(now).millisecondsSinceEpoch;
    final int mTo = monthEndOf(now).millisecondsSinceEpoch;
    final int lastFrom =
        DateTime(now.year, now.month - 1, 1).millisecondsSinceEpoch;
    final DateTime wStart = weekStartOf(now);
    final (int, int) thisMonth =
        await _flowTotals(db, mFrom, mTo, bookId);
    final (int, int) lastMonth =
        await _flowTotals(db, lastFrom, mFrom, bookId);
    final List<FlowRecord> rows =
        await dao.listRange(db, mFrom, mTo, bookId: bookId);
    int recordTotal = 0;
    final List<int> week = List<int>.filled(7, 0);
    final int dayCount = day0.day;
    final List<int> daily = List<int>.filled(dayCount, 0);
    for (final FlowRecord r in rows) {
      if (!r.countableIncome) continue;
      recordTotal += r.amountCents;
    }
    // 分桶取数只按流水，不依赖 ref_type（F11）；报销冲减单没有 income 流水。
    final List<Map<String, Object?>> flows = await db.rawQuery(
      'SELECT occurred_at AS occurred_at, amount AS amount '
      'FROM ${AccountDb.entriesTable} '
      'WHERE book_id = ? AND occurred_at >= ? AND occurred_at < ? '
      "AND entry_type = 'income'",
      <Object?>[bookId, mFrom, mTo],
    );
    for (final Map<String, Object?> r in flows) {
      final int cents = Money.centsOfText(r['amount']);
      final DateTime at = DateTime.fromMillisecondsSinceEpoch(
        (r['occurred_at'] as int?) ?? 0,
      );
      final int widx = at.difference(wStart).inDays;
      if (widx >= 0 && widx < 7) week[widx] += cents;
      final int didx = at.day - 1;
      if (didx >= 0 && didx < dayCount) daily[didx] += cents;
    }
    return FlowIncomeStats(
      flowTotalCents: thisMonth.$2,
      recordTotalCents: recordTotal,
      lastMonthFlowCents: lastMonth.$2,
      weekCents: week,
      dailyCents: daily,
    );
  }

  /// IF-F07 待报销清单：`reimburse_state='pending'` 的单据与合计，纯读。
  Future<({List<FlowRecord> records, int totalCents})>
      reimbursementPending(DatabaseExecutor db) async {
    final List<FlowRecord> records = await dao.reimbursementPending(db);
    final int total = records.fold<int>(
      0,
      (int a, FlowRecord r) => a + r.amountCents,
    );
    return (records: records, totalCents: total);
  }

  /// 快速记：最近用过的 5 个类型 / 3 个账户，按流水聚合现算（F14）。
  Future<({List<int> categoryIds, List<int> accountIds})> recentPicks(
    DatabaseExecutor db, {
    int categoryLimit = 5,
    int accountLimit = 3,
    String bookId = 'default',
  }) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT category_id AS category_id, account_id AS account_id '
      'FROM ${AccountDb.entriesTable} '
      'WHERE book_id = ? AND category_id IS NOT NULL '
      "AND ref_type IN ('expense','income') "
      'ORDER BY occurred_at DESC, id DESC LIMIT 200',
      <Object?>[bookId],
    );
    final List<int> categories = <int>[];
    final List<int> accounts = <int>[];
    for (final Map<String, Object?> r in rows) {
      final int? c = r['category_id'] as int?;
      final int? a = r['account_id'] as int?;
      if (c != null && !categories.contains(c) && categories.length < categoryLimit) {
        categories.add(c);
      }
      if (a != null && !accounts.contains(a) && accounts.length < accountLimit) {
        accounts.add(a);
      }
    }
    return (categoryIds: categories, accountIds: accounts);
  }

  /// 单据详情：单据 + 关联流水（反查 idx_entries_ref）+ 交易后余额。
  Future<({FlowRecord record, double? balanceAfter})> loadRecordDetail(
    DatabaseExecutor db,
    int recordId,
  ) async {
    final FlowRecord? record = await dao.byId(db, recordId);
    if (record == null) throw StateError('收支单据不存在');
    final List<Map<String, Object?>> entries = await db.query(
      AccountDb.entriesTable,
      columns: <String>['balance_after'],
      where: 'ref_type = ? AND ref_id = ?',
      whereArgs: <Object?>[record.kind.refType, recordId],
      orderBy: 'id DESC',
      limit: 1,
    );
    final double? after = entries.isEmpty
        ? null
        : Money.yuan(entries.first['balance_after'] as String?);
    return (record: record, balanceAfter: after);
  }
}
