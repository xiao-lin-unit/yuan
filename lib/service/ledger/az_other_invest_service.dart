import 'package:yuan/database/ledger/az_entry_type.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/utils/money.dart';

/// A6 记录表的三种业务类型。A6 的「卖出」就是资金离开，不另设提现。
/// 【所属模块】service/ledger · 其他投资
/// 【实现功能】买入 / 卖出 / 收益共用一张记录表，按此值区分方向与展示文案。
/// 【使用限制】只用于 A6；写回 DDL 的 kind 列用 dbValue。
/// 【入参与结果】三值枚举；无入参。
/// 【异常与调用方处理】不抛异常。
enum AzOtherInvestKind {
  buy('buy', '买入'),
  sell('sell', '卖出'),
  income('income', '收益');

  const AzOtherInvestKind(this.dbValue, this.label);
  final String dbValue;
  final String label;
}

/// 一个收益周期的起止与展示键。
/// 【所属模块】service/ledger · 其他投资
/// 【实现功能】承载周期起点、终点、天数与唯一键，供逐期生成收益记录与页面筛选。
/// 【使用限制】不可变；纯计算产物，不写库；终点可能已被到期日截断。
/// 【入参与结果】构造收 start / end / key；days 由起止推导。
/// 【异常与调用方处理】不抛异常。
class AzOtherInvestPeriod {
  const AzOtherInvestPeriod({
    required this.start,
    required this.end,
    required this.key,
  });

  final DateTime start;
  final DateTime end;
  final String key;

  int get days {
    final int d = end.difference(start).inDays;
    return d > 0 ? d : 1;
  }
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime _advance(DateTime d, double value, String unit) {
  final int v = value.round();
  return switch (unit) {
    'day' => DateTime.fromMillisecondsSinceEpoch(
        d.millisecondsSinceEpoch + (value * 86400000).round()),
    'month' => DateTime(d.year, d.month + v, d.day, d.hour, d.minute,
        d.second, d.millisecond),
    'quarter' => DateTime(d.year, d.month + 3 * v, d.day, d.hour, d.minute,
        d.second, d.millisecond),
    'year' => DateTime(d.year + v, d.month, d.day, d.hour, d.minute,
        d.second, d.millisecond),
    _ => d,
  };
}

/// 从起始日按周期推演全部周期；到 `dueAt` 截止，无到期日时最多推到 `now`。
/// 【所属模块】service/ledger · 其他投资
/// 【实现功能】逐期生成起止与唯一键，末周期按到期日截断；不预生成未来周期由调用方按 end 过滤。
/// 【使用限制】纯函数；unit 不认识时返回空；最多 1200 期防死循环。
/// 【入参与结果】收起始日 / 周期数值与单位 / 到期日 / 当前时间；返回周期列表。
/// 【异常与调用方处理】不抛异常；配置不全返回空列表。
List<AzOtherInvestPeriod> azOtherInvestPeriods({
  required DateTime start,
  required double value,
  required String unit,
  DateTime? dueAt,
  required DateTime now,
  int maxPeriods = 1200,
}) {
  if (value <= 0 ||
      (unit != 'day' &&
          unit != 'month' &&
          unit != 'quarter' &&
          unit != 'year')) {
    return const <AzOtherInvestPeriod>[];
  }
  final List<AzOtherInvestPeriod> out = <AzOtherInvestPeriod>[];
  DateTime cursor = start;
  for (int i = 0; i < maxPeriods; i++) {
    DateTime end = _advance(cursor, value, unit);
    if (!end.isAfter(cursor)) break;
    if (dueAt != null && end.isAfter(dueAt)) end = dueAt;
    if (!end.isAfter(cursor)) break;
    out.add(AzOtherInvestPeriod(
      start: cursor,
      end: end,
      key: '${_ymd(cursor)}~${_ymd(end)}',
    ));
    cursor = end;
    if (dueAt != null && !cursor.isBefore(dueAt)) break;
    if (dueAt == null && !cursor.isBefore(now)) break;
  }
  return out;
}

/// A6「其他投资」的唯一交易入口：买入 / 卖出 / 收益到账确认；卖出即资金取回，不另设提现。
/// 【所属模块】service/ledger · 其他投资
/// 【实现功能】同事务写记录表、按周期补齐已到期收益记录、校验资金上限并写账户流水；收益只补齐到今天，不预排未来。
/// 【使用限制】只处理 asset_class='A6'；页面不得分别调用资债与账户两个接口；不自建事务；不在事务 body 内刷新快照；软件不联网取行情。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / refreshAccounts；四个公开动作返回 `Future<void>`，必须 await。
/// 【异常与调用方处理】金额 <=0、超账面市值但未确认、账户非法、记录不属于该资产或 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示用户。
class AzOtherInvestService {
  const AzOtherInvestService({
    required this.uow,
    required this.dao,
    required this.catalog,
    required this.ledger,
    this.refreshAccounts,
  });

  final UnitOfWork uow;
  final AzDao dao;
  final AzController catalog;
  final AccountLedger ledger;

  /// 账户侧快照刷新：提交成功后执行，收发生资金进出的账户 id。
  final Future<void> Function(int accountId)? refreshAccounts;

  static const String _mainTable = 'az_assets';
  static const String _subTable = 'az_asset_other_invest';
  static const String _recordTable = 'az_asset_other_invest_record';

  /// 追加买入：写一条 buy 记录；debit=true 时同事务从账户出账。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】补齐已到期收益周期 → 写买入记录 → 可选 asset_buy 出账 → 提交后刷新两侧快照。
  /// 【使用限制】amount 必须 > 0；debit=true 时 accountId 必须是存在、未归档、种类符合 A6 策略的账户。
  /// 【入参与结果】收 assetId / amount / debit / 可选 accountId / occurredAt / note；返回 `Future<void>`。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛。
  Future<void> buy({
    required int assetId,
    required double amount,
    bool debit = false,
    int? accountId,
    DateTime? occurredAt,
    String note = '',
  }) async {
    if (amount <= 0) throw ArgumentError('买入金额必须大于 0');
    final DateTime at = occurredAt ?? DateTime.now();
    int touchedAccount = 0;
    await uow.run(
      (DatabaseExecutor txn) async {
        final _Rows rows = await _read(txn, assetId);
        await syncIncomeIn(txn, assetId, now: at);
        final int recordId = await _insertRecord(
          txn,
          rows,
          kind: AzOtherInvestKind.buy,
          amount: amount,
          at: at,
          accountId: debit ? accountId : null,
          note: note,
          // 不扣款 = 用户此前已买入、事后登记（契-14 历史持仓补录口径）。
          entryType: debit ? AzEntryType.trade : AzEntryType.backlog,
        );
        if (debit) {
          final int id = accountId ?? 0;
          await _assertAccount(txn, id, '扣款');
          await ledger.debit(
            txn,
            accountId: id,
            amount: amount,
            entryType: AccountEntryType.assetBuy,
            occurredAt: at,
            note: '买入「${rows.name}」',
            refType: 'asset_buy',
            refId: recordId,
          );
          touchedAccount = id;
        }
      },
      afterCommit: () async {
        await catalog.load();
        if (touchedAccount > 0 && refreshAccounts != null) {
          await refreshAccounts!(touchedAccount);
        }
      },
    );
  }

  /// 卖出：结束部分或全部投资并把资金取回账户，A6 里卖出即提现，不设第二个入口。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】补齐已到期收益周期 → 同事务自动确认已到账收益 → 按确认后的可卖出额度校验 → 写 sell 记录与 asset_sell 入账 → 提交后刷新。
  /// 【使用限制】accountId 必须是可用账户；allowOver 由弹层确认后置 true，默认 false 只作提示不禁止。
  /// 【入参与结果】收 assetId / amount / accountId / 可选 occurredAt / note / allowOver；返回 `Future<void>`。
  /// 【异常与调用方处理】未确认且超市值、账户非法、SQL 失败整体回滚；异常原样上抛。
  Future<void> sell({
    required int assetId,
    required double amount,
    required int accountId,
    DateTime? occurredAt,
    String note = '',
    bool allowOver = false,
  }) async {
    await _takeOut(
      assetId: assetId,
      amount: amount,
      accountId: accountId,
      occurredAt: occurredAt,
      note: note,
      allowOver: allowOver,
    );
  }

  Future<void> _takeOut({
    required int assetId,
    required double amount,
    required int accountId,
    DateTime? occurredAt,
    required String note,
    bool allowOver = false,
  }) async {
    if (amount <= 0) throw ArgumentError('金额必须大于 0');
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _Rows rows = await _read(txn, assetId);
        await syncIncomeIn(txn, assetId, now: at);
        // 甲做法：卖出时同事务把已到期的待到账收益自动确认，
        // 再按确认后的可卖出额度算上限。用户不必先点「确认到账」，
        // 也不会出现「收益了 1000 却只能卖 50000」的口径分裂。
        await _confirmDueIncomeIn(txn, assetId, at, rows);
        await _assertAccount(txn, accountId, '到账');
        final double current =
            await _valueIn(txn, assetId, rows.sub);
        // 超过账面市值不是禁止条件：弹层已把差异告知并收过一次确认，
        // 确认后（allowOver=true）按实际发生额照常写记录、照常入账。
        // 账面市值可能因录入口径没对齐而偏低，软件不借此审判事实。
        if (!allowOver && amount > current + 1e-9) {
          throw ArgumentError(
              '本次金额超过当前账面市值 ${_fmt(current, 2)} 元，请确认后重试');
        }
        final int recordId = await _insertRecord(
          txn,
          rows,
          kind: AzOtherInvestKind.sell,
          amount: amount,
          at: at,
          accountId: accountId,
          note: note,
        );
        await ledger.credit(
          txn,
          accountId: accountId,
          amount: amount,
          entryType: AccountEntryType.assetSell,
          occurredAt: at,
          note: '卖出「${rows.name}」',
          refType: 'asset_sell',
          refId: recordId,
        );
      },
      afterCommit: () async {
        await catalog.load();
        if (refreshAccounts != null) await refreshAccounts!(accountId);
      },
    );
  }

  /// 手动确认一条收益记录到账：pending → received，累加主表 total_gain。卖出时服务会自动确认，这里只是用户提前确认的入口。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】收益留在投资里继续计市值，只有卖出才写账户流水；已确认的收益计入当前市值与总收益。
  /// 【使用限制】记录必须属于该资产、kind=income 且 state=pending；重复确认直接返回。
  /// 【入参与结果】收 assetId / recordId；返回 `Future<void>`。
  /// 【异常与调用方处理】记录不存在或不属于该资产抛 ArgumentError；SQL 失败整体回滚。
  Future<void> confirmIncome({
    required int assetId,
    required int recordId,
  }) async {
    await uow.run(
      (DatabaseExecutor txn) async {
        final _Rows rows = await _read(txn, assetId);
        final List<Map<String, Object?>> found = await txn.query(
          _recordTable,
          where: 'id = ? AND asset_id = ?',
          whereArgs: <Object?>[recordId, assetId],
          limit: 1,
        );
        if (found.isEmpty) {
          throw ArgumentError('收益记录不存在或不属于该资产');
        }
        final Map<String, Object?> rec = found.first;
        if (rec['kind'] != 'income') {
          throw ArgumentError('只能确认收益记录');
        }
        if (rec['state'] == 'received') return;
        final double amount = _num(rec['amount']);
        await dao.update(txn, _recordTable, recordId, <String, Object?>{
          'state': 'received',
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
        await dao.update(txn, _mainTable, assetId, <String, Object?>{
          'total_gain':
              Money.addText(rows.main['total_gain'], amount, padZeros: true),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 在一次 A6 动作之外单独补齐已到期收益记录（仍需自身事务）。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】给新增或历史数据补收益周期，复用事务内同一份生成逻辑。
  /// 【使用限制】不在另一个 uow.run 内调用；需要事务内补请用 syncIncomeIn。
  /// 【入参与结果】收 assetId；返回 `Future<void>`。
  /// 【异常与调用方处理】资产不存在抛 StateError；SQL 失败整体回滚。
  Future<void> syncIncome({required int assetId}) async {
    await uow.run(
      (DatabaseExecutor txn) async {
        await _read(txn, assetId);
        await syncIncomeIn(txn, assetId);
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 事务内按收益周期补齐记录：只生成 end <= now 的已到期周期，未来不预排。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】读主表 start_date 与次表周期 / 收益率 / 到期日，按周期逐期写 pending 收益记录；已有 period 跳过，幂等。
  /// 【使用限制】必须在 uow.run 事务内调用；周期配置不全或无收益率与到期收入时不生成；生成时算定金额，往期不重算。
  /// 【入参与结果】收 txn / assetId / 可选 now；返回 `Future<void>`。
  /// 【异常与调用方处理】SQL 异常上抛并整体回滚；资产不存在抛 StateError。
  Future<void> syncIncomeIn(
    DatabaseExecutor txn,
    int assetId, {
    DateTime? now,
  }) async {
    final _Rows rows = await _read(txn, assetId);
    final DateTime today = now ?? DateTime.now();
    final Map<String, Object?> sub = rows.sub;
    final double cycleValue = _num(sub['cycle_value']);
    final String cycleUnit = (sub['cycle_unit'] ?? '').toString();
    if (cycleValue <= 0 || cycleUnit.isEmpty) return;

    final int startMs = _num(rows.main['start_date']).toInt() > 0
        ? _num(rows.main['start_date']).toInt()
        : _num(rows.main['created_at']).toInt();
    if (startMs <= 0) return;
    final DateTime start = DateTime.fromMillisecondsSinceEpoch(startMs);
    final int dueMs = _num(sub['due_at']).toInt();
    final DateTime? dueAt =
        dueMs > 0 ? DateTime.fromMillisecondsSinceEpoch(dueMs) : null;
    if (dueAt != null && !start.isBefore(dueAt)) return;

    final List<AzOtherInvestPeriod> all = azOtherInvestPeriods(
      start: start,
      value: cycleValue,
      unit: cycleUnit,
      dueAt: dueAt,
      now: today,
    );
    if (all.isEmpty) return;

    final List<Map<String, Object?>> existing = await txn.query(
      _recordTable,
      columns: <String>['period'],
      where: 'asset_id = ? AND kind = ?',
      whereArgs: <Object?>[assetId, AzOtherInvestKind.income.dbValue],
    );
    final Set<String> seen = <String>{
      for (final Map<String, Object?> r in existing)
        (r['period'] ?? '').toString(),
    };

    // 收益率优先；没填收益率时按「到期收入金额 − 累计投入」在全部周期数上均摊。
    final double rate = _num(sub['annual_rate']);
    final double incomeTarget = _num(sub['income_amount']);
    final double baseInvest = _num(sub['invest_amount']);
    // 没填收益率时按「到期收入 − 累计投入」在全部周期上均摊；
    // 没有到期日就推不出总期数，宁可不生成也不把收益提前摊完。
    final double flatPerPeriod = rate <= 0 &&
            dueAt != null &&
            incomeTarget > baseInvest
        ? (incomeTarget - baseInvest) / all.length
        : 0;
    if (rate <= 0 && flatPerPeriod <= 0) return;

    final List<Map<String, Object?>> records = await txn.query(
      _recordTable,
      columns: <String>['kind', 'amount', 'occurred_at'],
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
    );
    for (final AzOtherInvestPeriod p in all) {
      if (p.end.isAfter(today)) break;
      if (seen.contains(p.key)) continue;
      final int endMs = p.end.millisecondsSinceEpoch;
      double base = baseInvest;
      for (final Map<String, Object?> r in records) {
        if (_num(r['occurred_at']).toInt() > endMs) continue;
        final double a = _num(r['amount']);
        switch ((r['kind'] ?? '').toString()) {
          case 'buy':
            base += a;
            break;
          case 'sell':
            base -= a;
            break;
          default:
            break;
        }
      }
      if (base < 0) base = 0;
      final double amount = rate > 0
          ? base * rate * p.days / 365
          : flatPerPeriod;
      if (amount <= 0) continue;
      await dao.insert(
        txn,
        _recordTable,
        _stamped(<String, Object?>{
          'asset_id': assetId,
          'sub_asset_id': _num(sub['id']).toInt(),
          'kind': AzOtherInvestKind.income.dbValue,
          // 按周期补齐的是「过去已到期、事后登记」的事实，不是交易动作。
          'entry_type': AzEntryType.backlog,
          'amount': _fmt(amount, 2),
          'occurred_at': endMs,
          'period': p.key,
          'state': 'pending',
          'account_id': null,
          'note': '',
        }, today),
      );
    }
    // 已有 period 全部跳过时不写任何东西，补齐逻辑天然幂等。
  }

  /// 写一条 A6 记录；entryType 由调用方按来源给：
  /// 真实交易动作 `trade`、不扣款的补录买入 `backlog`。
  Future<int> _insertRecord(
    DatabaseExecutor txn,
    _Rows rows, {
    required AzOtherInvestKind kind,
    required double amount,
    required DateTime at,
    int? accountId,
    String note = '',
    String entryType = AzEntryType.trade,
  }) async {
    return dao.insert(
      txn,
      _recordTable,
      _stamped(<String, Object?>{
        'asset_id': rows.assetId,
        'sub_asset_id': _num(rows.sub['id']).toInt(),
        'kind': kind.dbValue,
        'entry_type': entryType,
        'amount': _fmt(amount, 2),
        'occurred_at': at.millisecondsSinceEpoch,
        'period': null,
        'state': 'confirmed',
        'account_id': accountId,
        'note': note,
      }, at),
    );
  }

  /// 卖出前自动确认已到期收益：pending → received，并一次累加主表 total_gain。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】只认周期末不晚于本次卖出日的待到账收益；与 syncIncomeIn 同基准，未来周期不预排、不确认。
  /// 【使用限制】必须在 uow.run 事务内调用，且在 syncIncomeIn 之后、算可卖出额度之前；与卖出记录同一事务，失败整体回滚。
  /// 【入参与结果】收 txn / assetId / 本次发生日 / 已读主次表；返回 `Future<void>`。
  /// 【异常与调用方处理】SQL 异常上抛并整体回滚；无待确认记录直接返回。
  Future<void> _confirmDueIncomeIn(
    DatabaseExecutor txn,
    int assetId,
    DateTime at,
    _Rows rows,
  ) async {
    final List<Map<String, Object?>> due = await txn.query(
      _recordTable,
      where: 'asset_id = ? AND kind = ? AND state = ? AND occurred_at <= ?',
      whereArgs: <Object?>[
        assetId,
        AzOtherInvestKind.income.dbValue,
        'pending',
        at.millisecondsSinceEpoch,
      ],
    );
    if (due.isEmpty) return;
    int totalCents = 0;
    for (final Map<String, Object?> r in due) {
      totalCents += Money.centsOfText(r['amount']);
      await dao.update(
        txn,
        _recordTable,
        _num(r['id']).toInt(),
        <String, Object?>{
          'state': 'received',
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
      );
    }
    await dao.update(txn, _mainTable, assetId, <String, Object?>{
      'total_gain': Money.fromCents(
          Money.centsOfText(rows.main['total_gain']) + totalCents,
          padZeros: true),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 事务内当前市值：与 AzMath.otherInvestValueOf 同一份公式，不用提交前的旧快照。
  /// 【所属模块】service/ledger · 其他投资
  /// 【实现功能】读记录表现算「投入 + 买入 + 已到账收益 − 卖出」，供卖出上限校验。
  /// 【使用限制】必须在 uow.run 事务内调用；纯读。
  /// 【入参与结果】收 txn / assetId / 次表行；返回 double（夹到 0）。
  /// 【异常与调用方处理】SQL 异常上抛并整体回滚。
  Future<double> _valueIn(
    DatabaseExecutor txn,
    int assetId,
    Map<String, Object?> sub,
  ) async {
    final List<Map<String, Object?>> rows = await txn.query(
      _recordTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
    );
    double invested = _num(sub['invest_amount']);
    double income = 0;
    double out = 0;
    for (final Map<String, Object?> r in rows) {
      final double a = _num(r['amount']);
      switch ((r['kind'] ?? '').toString()) {
        case 'buy':
          invested += a;
          break;
        case 'sell':
          out += a;
          break;
        case 'income':
          if (r['state'] == 'received') income += a;
          break;
        default:
          break;
      }
    }
    final double v = invested + income - out;
    return v > 0 ? v : 0;
  }

  Future<void> _assertAccount(
    DatabaseExecutor txn,
    int id,
    String action,
  ) async {
    if (id <= 0) throw ArgumentError('请选择$action账户');
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind', 'archived'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty || (rows.first['archived'] as int? ?? 0) != 0) {
      throw ArgumentError('$action账户不存在或已归档');
    }
    final AzTypePolicy policy = AzTypePolicies.of('A6');
    for (final AzFieldSpec f in policy.fields) {
      if (f.column != policy.debitAccountColumn ||
          f.accountKinds.isEmpty) {
        continue;
      }
      final String kind = (rows.first['kind'] as String?) ?? '';
      if (!f.accountKinds.contains(kind)) {
        throw ArgumentError('$action账户类型不符合「其他投资」的要求');
      }
    }
  }

  Future<_Rows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      _mainTable,
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('资产不存在或已删除');
    if ((mains.first['asset_class'] ?? '').toString() != 'A6') {
      throw ArgumentError('该资产不是其他投资');
    }
    final List<Map<String, Object?>> subs = await txn.query(
      _subTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('其他投资次表记录不存在');
    return _Rows(
      assetId: assetId,
      main: mains.first,
      sub: subs.first,
      name: (mains.first['name'] ?? '').toString(),
    );
  }

  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  static String _fmt(double v, int digits) =>
      v.toStringAsFixed(digits);

  static Map<String, Object?> _stamped(
    Map<String, Object?> values,
    DateTime at,
  ) =>
      <String, Object?>{
        ...values,
        'created_at': at.millisecondsSinceEpoch,
        'updated_at': at.millisecondsSinceEpoch,
        'revision': 1,
      };
}

class _Rows {
  const _Rows({
    required this.assetId,
    required this.main,
    required this.sub,
    required this.name,
  });

  final int assetId;
  final Map<String, Object?> main;
  final Map<String, Object?> sub;
  final String name;
}
