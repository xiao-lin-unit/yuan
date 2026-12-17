import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/utils/money.dart';

/// 一条基金买入批次的只读视图：剩余份额 = 买入份额 − 已分摊卖出份额。
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】把事务内 SQL 与页面内存快照两种来源统一成同一种输入，供 FIFO 与锁定期计算共用。
/// 【使用限制】不可变；调用方必须按 id 升序传入；remaining 可能为 0。
/// 【入参与结果】构造收 id / 买入净值 / 买入份额 / 费率 / 买入时间 / 已卖出份额；消费方只读。
/// 【异常与调用方处理】不抛异常；非法数值由调用方按 0 处理。
class AzFundBatchView {
  const AzFundBatchView({
    required this.id,
    required this.nav,
    required this.quantity,
    required this.feeRate,
    required this.createdAt,
    required this.sold,
  });

  final int id;
  final double nav;
  final double quantity;
  final double feeRate;
  final int createdAt;
  final double sold;

  double get remaining => quantity - sold;
}

/// 本次「可卖份额」的计算结果。
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】承载按 FIFO 顺序连续可卖的份额、被封闭期挡住的份额与最近解锁日。
/// 【使用限制】不可变；quantity 不含被锁定批次之后的份额（先买先卖不可越过）。
/// 【入参与结果】构造收 quantity / locked / nextUnlockAt；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzFundSellable {
  const AzFundSellable({
    required this.quantity,
    required this.locked,
    required this.nextUnlockAt,
  });

  final double quantity;
  final double locked;
  final DateTime? nextUnlockAt;
}

/// 单笔买入批次的解锁时刻；无有效封闭期配置返回 null。
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】按 day / month / year 把「买入时间 + 封闭期」换算成 DateTime；day 支持小数天数。
/// 【使用限制】纯函数；月 / 年按整数进日历，月末溢出由 DateTime 自然顺延。
/// 【入参与结果】收买入毫秒、数值与单位；返回 DateTime?。
/// 【异常与调用方处理】不抛异常；未知单位返回 null。
DateTime? azFundUnlockAt(int createdAtMs, double value, String unit) {
  if (value <= 0) return null;
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(createdAtMs);
  switch (unit) {
    case 'day':
      return DateTime.fromMillisecondsSinceEpoch(
          createdAtMs + (value * 86400000).round());
    case 'month':
      return DateTime(d.year, d.month + value.round(), d.day, d.hour,
          d.minute, d.second, d.millisecond);
    case 'year':
      return DateTime(d.year + value.round(), d.month, d.day, d.hour,
          d.minute, d.second, d.millisecond);
    default:
      return null;
  }
}

/// 按 FIFO 顺序算「本次最多能卖多少份」：遇到未解锁批次即停，后面的份额
/// 不越过它（先买先卖），被挡住的份额与最近解锁日一并返回给页面做提示。
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】页面弹层与事务内强校验共用这一份公式，锁定期只按各买入批次的 created_at 逐笔算。
/// 【使用限制】纯函数；batches 必须已按 id 升序；无有效封闭期时全部剩余份额可卖。
/// 【入参与结果】收批次列表、是否封闭期、封闭期数值与单位、当前时间；返回 AzFundSellable。
/// 【异常与调用方处理】不抛异常；批次为空返回 quantity=0。
AzFundSellable azFundSellableOf({
  required List<AzFundBatchView> batches,
  required bool hasLock,
  required double lockValue,
  required String lockUnit,
  required DateTime now,
}) {
  final bool effectiveLock = hasLock &&
      lockValue > 0 &&
      (lockUnit == 'day' || lockUnit == 'month' || lockUnit == 'year');
  double sellable = 0;
  double locked = 0;
  DateTime? nextUnlock;
  bool blocked = false;
  for (final AzFundBatchView b in batches) {
    final double rem = b.remaining;
    if (rem <= 1e-9) continue;
    if (blocked) {
      locked += rem;
      continue;
    }
    final DateTime? unlock = effectiveLock
        ? azFundUnlockAt(b.createdAt, lockValue, lockUnit)
        : null;
    if (unlock != null && now.isBefore(unlock)) {
      blocked = true;
      locked += rem;
      if (nextUnlock == null || unlock.isBefore(nextUnlock)) {
        nextUnlock = unlock;
      }
      continue;
    }
    sellable += rem;
  }
  return AzFundSellable(
    quantity: sellable,
    locked: locked,
    nextUnlockAt: nextUnlock,
  );
}

/// A5 基金的交易动作入口：再次买入 / 卖出 / 更新当前净值。
///
/// 【成本净值 cost_nav 只在买的时候重算，卖出与改净值都不动它】
///  · 历史补录：cost_nav = 用户填的成本净值；total_cost = cost_nav × 份额。
///  · 首次买入：手续费 = 买入金额 × 费率；份额 =（买入金额 − 手续费）/ 净值；
///    cost_nav = 买入金额 / 份额；total_cost = 买入金额。
///  · 再次买入：cost_nav =（原总成本 + 买入金额）/（原份额 + 本次份额）。
///  · 卖出：cost_nav 保持不变，total_cost 按 cost_nav × 卖出份额结转。
///  · 更新当前净值：只改 current_nav，不改 cost_nav / 份额 / 总成本。
///
/// 【卖出口径】净额 = 卖出净值 × 份额 − 赎回费；按 FIFO 写 sell_fill 分摊；
/// 已实现收益 = 净额 − cost_nav × 卖出份额，累加主表 total_gain；
/// 净额累加次表 confirmed_income、赎回费累加 total_redemption_fee；
/// 资金按净额写一条 asset_sell 入账；份额可清仓为 0（v2 Schema）。
///
/// 【所属模块】service/ledger · 基金交易
/// 【实现功能】同事务处理买入批次 / 加权成本 / FIFO 卖出分摊 / 封闭期校验 / 当前净值更新与账户流水；全部动作与账户流水同处一个 UnitOfWork.run。
/// 【使用限制】只处理 asset_class='A5'；页面不得分别调用资债与账户两个接口；不自建事务；不在事务 body 内刷新快照；软件不联网取净值；分红暂未实现。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / refreshAccounts；buyAgain / sell / updateCurrentNav 返回 `Future<void>`，必须 await。
/// 【异常与调用方处理】净值、金额、份额 <= 0，费率越界，超出可卖份额，账户非法，批次不足或 SQL 失败均抛错并整体回滚；调用方自行 try/catch 提示用户并保持旧快照。
class AzFundTradeService {
  const AzFundTradeService({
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

  /// 账户侧快照刷新：提交成功后执行，收被扣款 / 到账的账户 id。
  final Future<void> Function(int accountId)? refreshAccounts;

  static const String _mainTable = 'az_assets';
  static const String _subTable = 'az_asset_fund';
  static const String _buyTable = 'az_asset_fund_buy';
  static const String _sellTable = 'az_asset_fund_sell';
  static const String _fillTable = 'az_asset_fund_sell_fill';

  /// 再次买入：一次申购的份额、成本与账户出账在同一个事务里落库。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按买入金额与费率算出本次份额，写买入批次并更新次表汇总；debit=true 时按买入金额从默认扣款账户出账。
  /// 【使用限制】debit=true 时 accountId 必须是存在、未归档且符合 A5 策略账户种类的账户；debit=false 只补登历史批次，不写账户流水。
  /// 【入参与结果】收 assetId / nav / amount / feeRate / debit / 可选 accountId 与 occurredAt；返回 `Future<void>`，调用方必须 await。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛，调用方需自行 try/catch。
  Future<void> buyAgain({
    required int assetId,
    required double nav,
    required double amount,
    required double feeRate,
    required bool debit,
    int? accountId,
    DateTime? occurredAt,
  }) async {
    if (nav <= 0) throw ArgumentError('买入净值必须大于 0');
    if (amount <= 0) throw ArgumentError('买入金额必须大于 0');
    if (feeRate < 0 || feeRate >= 1) {
      throw ArgumentError('买入费率须小于 100%');
    }
    final double fee = amount * feeRate;
    final double qty = (amount - fee) / nav;
    if (qty <= 0) throw ArgumentError('买入金额扣完手续费后买不到份额');
    int touchedAccount = 0;
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _FundRows rows = await _read(txn, assetId);
        final double oldQty = _num(rows.sub['quantity']);
        final double oldTotal = _num(rows.sub['total_cost']);
        final double newQty = oldQty + qty;
        final double newTotal = oldTotal + amount;
        final double newCostNav = newTotal / newQty;

        await dao.insert(
          txn,
          _buyTable,
          _stamped(<String, Object?>{
            'asset_id': assetId,
            'sub_asset_id': rows.subId,
            'buy_nav': _fmt(nav, 6),
            'buy_quantity': qty,
            'buy_fee_rate': feeRate,
            'debit_account_id': debit ? accountId : null,
          }, at),
        );
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'quantity': newQty,
          'cost_nav': _fmt(newCostNav, 6),
          'total_cost': _fmt(newTotal, 2),
          'current_nav': _fmt(nav, 6),
          'updated_at': at.millisecondsSinceEpoch,
        });

        if (debit) {
          final int id = accountId ?? 0;
          await _assertAccount(txn, id, '扣款');
          touchedAccount = id;
          await ledger.debit(
            txn,
            accountId: id,
            amount: amount,
            entryType: AccountEntryType.assetBuy,
            occurredAt: at,
            note: '再次买入「${rows.name}」· ${_fmt(qty, 2)} 份',
            refType: 'asset_buy',
            refId: assetId,
          );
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

  /// 卖出：按 FIFO 消耗已解锁批次，赎回净额自动划入到账账户。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】同事务写卖出记录与 sell_fill 分摊、按封闭期逐笔算可卖份额、结转已售成本并写回收益 / 确认收入 / 累计赎回费，再写一条 asset_sell 入账。
  /// 【使用限制】quantity 不得超过当前份额；未确认封闭期份额时还不得超过已解锁份额；净额必须 > 0；accountId 必须是可用流动资金账户；cost_nav 与 current_nav 不因卖出改变。
  /// 【入参与结果】收 assetId / nav / quantity / redemptionFee / accountId / 可选 allowLocked / occurredAt；返回 `Future<void>`。
  /// 【异常与调用方处理】未确认时封闭期未解锁、批次不足、账户非法、SQL 失败均整体回滚并原样上抛。
  Future<void> sell({
    required int assetId,
    required double nav,
    required double quantity,
    double redemptionFee = 0,
    required int accountId,
    bool allowLocked = false,
    DateTime? occurredAt,
  }) async {
    if (nav <= 0) throw ArgumentError('卖出净值必须大于 0');
    if (quantity <= 0) throw ArgumentError('卖出份额必须大于 0');
    if (redemptionFee < 0) throw ArgumentError('赎回费不能为负');
    final double net = nav * quantity - redemptionFee;
    if (net <= 0) throw ArgumentError('赎回净额必须大于 0');
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _FundRows rows = await _read(txn, assetId);
        await _assertAccount(txn, accountId, '到账');
        final double oldQty = _num(rows.sub['quantity']);
        if (quantity > oldQty + 1e-9) {
          throw ArgumentError('卖出份额不能超过持有份额');
        }
        final List<AzFundBatchView> batches =
            await _batches(txn, assetId, rows, at);
        final AzFundSellable sellable = azFundSellableOf(
          batches: batches,
          hasLock: _num(rows.sub['has_lock_period']) == 1,
          lockValue: _num(rows.sub['lock_value']),
          lockUnit: (rows.sub['lock_unit'] ?? '').toString(),
          now: at,
        );
        // 用户已在弹层确认「继续卖出」时才放宽封闭期；未确认时保持硬拦截。
        if (!allowLocked && quantity > sellable.quantity + 1e-9) {
          final String hint = sellable.nextUnlockAt == null
              ? ''
              : '，最近解锁日 ${_fmtDate(sellable.nextUnlockAt!)}';
          throw ArgumentError('本次最多可卖 ${_fmt(sellable.quantity, 2)} 份'
              '（${_fmt(sellable.locked, 2)} 份仍在封闭期内$hint）');
        }

        final double costNav = _num(rows.sub['cost_nav']);
        final double oldTotal = _num(rows.sub['total_cost']);
        final double realized = net - costNav * quantity;

        // ① 卖出记录（含到账账户）。
        final int sellId = await dao.insert(
            txn, _sellTable, _stamped(<String, Object?>{
          'asset_id': assetId,
          'sub_asset_id': rows.subId,
          'sell_nav': _fmt(nav, 6),
          'sell_quantity': quantity,
          'redemption_fee': _fmt(redemptionFee, 2),
          'credit_account_id': accountId,
        }, at));

        // ② FIFO 分摊：未确认时只消耗前面连续已解锁批次；用户确认后
        //    按 FIFO 顺序继续消耗封闭期批次，剩余量由 sell_fill 动态算。
        double left = quantity;
        for (final AzFundBatchView b in batches) {
          if (left <= 1e-9) break;
          final double remaining = b.remaining;
          if (remaining <= 1e-9) continue;
          final DateTime? unlock = _num(rows.sub['has_lock_period']) == 1
              ? azFundUnlockAt(b.createdAt,
                  _num(rows.sub['lock_value']),
                  (rows.sub['lock_unit'] ?? '').toString())
              : null;
          if (!allowLocked && unlock != null && at.isBefore(unlock)) break;
          final double take = remaining < left ? remaining : left;
          await dao.insert(
              txn, _fillTable, _stamped(<String, Object?>{
            'asset_id': assetId,
            'sub_asset_id': rows.subId,
            'sell_id': sellId,
            'buy_id': b.id,
            'quantity': take,
          }, at));
          left -= take;
        }
        if (left > 1e-9) {
          throw StateError('买入批次数量不足，无法按先进先出卖出');
        }

        // ③ 持仓汇总：成本净值不变，总成本按加权成本结转已售部分。
        final double newQty = (oldQty - quantity) < 1e-9 ? 0 : oldQty - quantity;
        // 成本净值按 6 位、总成本按 2 位写库，多次卖出会有不足 1 分的舍入
        // 残差；清仓时持仓为 0，总成本必须归 0，不留尾巴。
        final double restTotal = oldTotal - costNav * quantity;
        final double newTotal =
            (newQty <= 1e-9 || restTotal < 0.01) ? 0 : restTotal;
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'quantity': newQty,
          'total_cost': _fmt(newTotal, 2),
          'total_redemption_fee': Money.addText(
              rows.sub['total_redemption_fee'], redemptionFee),
          'confirmed_income':
              Money.addText(rows.sub['confirmed_income'], net),
          'updated_at': at.millisecondsSinceEpoch,
        });
        await dao.update(txn, _mainTable, assetId, <String, Object?>{
          'total_gain':
              Money.addText(rows.main['total_gain'], realized),
          'updated_at': at.millisecondsSinceEpoch,
        });

        // ④ 赎回资金自动到账。
        await ledger.credit(
          txn,
          accountId: accountId,
          amount: net,
          entryType: AccountEntryType.assetSell,
          occurredAt: at,
          note: '卖出「${rows.name}」· ${_fmt(quantity, 2)} 份',
          refType: 'asset_sell',
          refId: sellId,
        );
      },
      afterCommit: () async {
        await catalog.load();
        if (refreshAccounts != null) await refreshAccounts!(accountId);
      },
    );
  }

  /// 当前净值由用户自己填，不联网查询；只改 current_nav 一列。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】更新次表当前净值，不改成本净值 / 份额 / 总成本 / 收益，也不写账户流水。
  /// 【使用限制】nav 必须 > 0（列是 NOT NULL CHECK > 0，不能清空）；只处理 A5。
  /// 【入参与结果】收 assetId 与 nav；返回 `Future<void>`。
  /// 【异常与调用方处理】记录不存在抛 StateError；SQL 异常上抛并整体回滚。
  Future<void> updateCurrentNav({
    required int assetId,
    required double nav,
  }) async {
    if (nav <= 0) throw ArgumentError('当前净值必须大于 0');
    await uow.run(
      (DatabaseExecutor txn) async {
        final _FundRows rows = await _read(txn, assetId);
        await dao.update(txn, _subTable, rows.subId, <String, Object?>{
          'current_nav': _fmt(nav, 6),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 事务内读买入批次 + 已分摊卖出量；旧数据没有批次时补一条历史批次，
  /// 让「先买先卖」永远有消耗对象，价格取成本净值、费率 0。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按 id 升序组装 AzFundBatchView，供可卖份额计算与 FIFO 分摊共用。
  /// 【使用限制】必须在 uow.run 事务内调用；补批次与卖出在同一事务，失败一起回滚。
  /// 【入参与结果】收 txn / assetId / 主次表行 / 动作时间；返回批次列表。
  /// 【异常与调用方处理】SQL 异常上抛并整体回滚。
  Future<List<AzFundBatchView>> _batches(
    DatabaseExecutor txn,
    int assetId,
    _FundRows rows,
    DateTime at,
  ) async {
    final List<Map<String, Object?>> raw = await txn.rawQuery(
      'SELECT b.id, b.buy_nav, b.buy_quantity, b.buy_fee_rate, b.created_at, '
      'COALESCE((SELECT SUM(f.quantity) FROM az_asset_fund_sell_fill f '
      'WHERE f.buy_id = b.id), 0) AS sold '
      'FROM az_asset_fund_buy b WHERE b.asset_id = ? ORDER BY b.id ASC',
      <Object?>[assetId],
    );
    if (raw.isEmpty && _num(rows.sub['quantity']) > 0) {
      final int createdAt = _num(rows.sub['created_at']).toInt();
      final DateTime buyAt = createdAt > 0
          ? DateTime.fromMillisecondsSinceEpoch(createdAt)
          : at;
      final int id = await dao.insert(
          txn, _buyTable, _stamped(<String, Object?>{
        'asset_id': assetId,
        'sub_asset_id': rows.subId,
        'buy_nav': _fmt(_num(rows.sub['cost_nav']), 6),
        'buy_quantity': _num(rows.sub['quantity']),
        'buy_fee_rate': 0,
        'debit_account_id': null,
      }, buyAt));
      return <AzFundBatchView>[
        AzFundBatchView(
          id: id,
          nav: _num(rows.sub['cost_nav']),
          quantity: _num(rows.sub['quantity']),
          feeRate: 0,
          createdAt: buyAt.millisecondsSinceEpoch,
          sold: 0,
        ),
      ];
    }
    return <AzFundBatchView>[
      for (final Map<String, Object?> r in raw)
        AzFundBatchView(
          id: (r['id'] as num).toInt(),
          nav: _num(r['buy_nav']),
          quantity: _num(r['buy_quantity']),
          feeRate: _num(r['buy_fee_rate']),
          createdAt: (r['created_at'] as num?)?.toInt() ?? 0,
          sold: _num(r['sold']),
        ),
    ];
  }

  /// 事务内读主表 + 次表，避免用到提交前的旧内存快照。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按 assetId 取一条未删除的 A5 主表行与对应次表行，供加权计算与收益写回。
  /// 【使用限制】必须在 uow.run 事务内调用；不读内存快照、不刷新页面。
  /// 【入参与结果】收 txn / assetId；返回 _FundRows，调用方必须 await。
  /// 【异常与调用方处理】记录不存在抛 StateError；不是 A5 抛 ArgumentError；DAO 异常上抛并整体回滚。
  Future<_FundRows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      _mainTable,
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('基金记录不存在');
    if (mains.first['asset_class'] != 'A5') {
      throw ArgumentError('该记录不是基金，不能执行基金交易');
    }
    final List<Map<String, Object?>> subs = await txn.query(
      _subTable,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('基金次表不存在');
    return _FundRows(
      mains.first,
      subs.first,
      (subs.first['id'] as num).toInt(),
      (mains.first['name'] as String?) ?? '',
    );
  }

  /// 扣款 / 到账账户必须是存在、未归档且符合 A5 策略登记种类的账户。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】事务内校验账户，账户种类按 AzTypePolicies 的 accountKinds 读，不在服务里写死。
  /// 【使用限制】只在需要账户动作时调用；必须在 uow.run 事务内；不写库。
  /// 【入参与结果】收 txn / accountId / 动作名（扣款 / 到账）；返回 `Future<void>`，无异常即合法。
  /// 【异常与调用方处理】账户不存在、已归档或种类不符抛 ArgumentError，整笔交易回滚。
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
    // 账户种类按 A5 策略登记（流动资金账户），不在服务里写死类型。
    final AzTypePolicy policy = AzTypePolicies.of('A5');
    for (final AzFieldSpec f in policy.fields) {
      if (f.column != policy.debitAccountColumn ||
          f.accountKinds.isEmpty) {
        continue;
      }
      final String kind = (rows.first['kind'] as String?) ?? '';
      if (!f.accountKinds.contains(kind)) {
        throw ArgumentError('$action账户类型不符合「基金」的要求');
      }
    }
  }

  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim()) ?? 0;
  }

  /// 定点小数文本：金额列是 TEXT，净值保留 6 位，金额保留 2 位。
  static String _fmt(double v, int digits) {
    final String s = v.toStringAsFixed(digits);
    return s.contains('.')
        ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
        : s;
  }

  static String _fmtDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// 给批次记录补留痕三件套。
  /// 【所属模块】service/ledger · 基金交易
  /// 【实现功能】按动作发生时间补 created_at / updated_at / revision，不覆盖业务列。
  /// 【使用限制】只在事务内、insert 之前调用；时间戳取动作时间，不是写库时刻。
  /// 【入参与结果】收业务列 Map 与 DateTime；返回补齐后的新 Map。
  /// 【异常与调用方处理】不抛异常；调用方需保证业务列名都在目标表 DDL 中。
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

class _FundRows {
  const _FundRows(this.main, this.sub, this.subId, this.name);

  final Map<String, Object?> main;
  final Map<String, Object?> sub;
  final int subId;
  final String name;
}
