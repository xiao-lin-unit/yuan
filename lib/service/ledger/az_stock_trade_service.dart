import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/utils/money.dart';

/// A4 股票的交易动作入口：再次买入 / 卖出 / 更新实时价。
///
/// 【两套成本并存，别混】
///  · 展示成本价 `cost_price`＝加权平均成本＝（累计买入金额＋累计手续费）/累计买入股数；
///    **只在买入时重算，卖出不重算**（卖出后剩余持股仍沿用该成本价）。
///  · 批次表 `az_asset_stock_buy` / `sell_fill` 按买入时间先进先出消耗，
///    每批保留自己的买入价与剩余数量，**只用于红利税归属可计算**，不改展示成本价。
///
/// 【所属模块】service/ledger · 股票交易
/// 【实现功能】再次买入按加权平均重算成本价并写买入批次；卖出按 FIFO 消耗批次、写卖出与分摊记录、资金自动划入绑定账户；实时价由用户填写。全部动作与账户流水同处一个 UnitOfWork.run。
/// 【使用限制】只处理 asset_class='A4'；页面不得分别调用资债与账户两个接口；不得自建事务；不得在 body 内刷新快照；软件不联网取行情。
/// 【入参与结果】构造收 uow / dao / catalog / ledger / refreshAccounts；buyAgain / sell / updateCurrentPrice 返回 `Future<void>`，必须 await。
/// 【异常与调用方处理】单价、数量 <=0、手续费为负、卖出数量超过持股、净额 <=0、账户非法、批次不足均抛 ArgumentError / StateError 并整体回滚；调用方自行 try/catch 提示用户并保持旧快照。
class AzStockTradeService {
  const AzStockTradeService({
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

  /// 再次买入：加权成本 =（当前持仓成本 + 本次买入金额 + 本次手续费）/（原持股 + 本次股数）。
  /// 【所属模块】service/ledger · 股票交易
  /// 【实现功能】同事务写买入批次、按加权平均更新次表 cost_price / total_quantity / total_cost / total_commission；debit=true 时再写一条 asset_buy 出账。
  /// 【使用限制】debit=true 时 accountId 必须是存在、未归档的 K4 投资账户；debit=false 只补登历史批次，不写账户流水。
  /// 【入参与结果】收 assetId / price / quantity / fee / debit / 可选 accountId 与 occurredAt；返回 `Future<void>`。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚（批次、次表、账户流水一起撤销）；异常原样上抛。
  Future<void> buyAgain({
    required int assetId,
    required double price,
    required double quantity,
    double fee = 0,
    required bool debit,
    int? accountId,
    DateTime? occurredAt,
  }) async {
    if (price <= 0) throw ArgumentError('买入单价必须大于 0');
    if (quantity <= 0) throw ArgumentError('买入数量必须大于 0');
    if (fee < 0) throw ArgumentError('手续费不能为负');
    int touchedAccount = 0;
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _StockRows rows = await _read(txn, assetId);
        final double oldQty = _num(rows.sub['total_quantity']);
        final double oldTotal = _num(rows.sub['total_cost']);
        final double amount = price * quantity + fee;
        final double newQty = oldQty + quantity;
        final double newTotal = oldTotal + amount;
        final double newCost = newTotal / newQty;

        // ① 买入批次：先进先出的消耗对象，同时保留该批自己的买入价。
        await dao.insert(txn, 'az_asset_stock_buy', _stamped(<String, Object?>{
          'asset_id': assetId,
          'sub_asset_id': rows.subId,
          'buy_price': _fmt(price, 6),
          'buy_quantity': quantity,
          'remaining_quantity': quantity,
          'buy_fee': _fmt(fee, 2),
          'sell_state': 'unsold',
        }, at));

        // ② 展示成本价与持仓汇总。
        await dao.update(txn, 'az_asset_stock', rows.subId,
            <String, Object?>{
              'cost_price': _fmt(newCost, 6),
              'total_quantity': newQty,
              'total_cost': _fmt(newTotal, 2),
              'total_commission':
                  Money.addText(rows.sub['total_commission'], fee),
              'updated_at': at.millisecondsSinceEpoch,
            });

        // ③ 账户出账：与上面两步同一个事务。
        if (debit) {
          final int id = accountId ?? 0;
          await _assertInvestmentAccount(txn, id, '扣款');
          touchedAccount = id;
          await ledger.debit(
            txn,
            accountId: id,
            amount: amount,
            entryType: AccountEntryType.assetBuy,
            occurredAt: at,
            note: '再次买入「${rows.name}」· ${_fmt(quantity, 0)} 股',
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

  /// 卖出：优先消耗最早买入批次，卖出金额 = 卖出价 × 股数 − 手续费，自动划入到账账户。
  /// 【所属模块】service/ledger · 股票交易
  /// 【实现功能】同事务写卖出记录、按 FIFO 写 sell_fill 并回写各批次剩余数量与状态；按展示加权成本结转已售成本、累加主表 total_gain；写一条 asset_sell 入账。
  /// 【使用限制】quantity 不得超过剩余持股；净额必须 > 0；accountId 必须是可用的 K4 投资账户；展示 cost_price 不因卖出重算。
  /// 【入参与结果】收 assetId / price / quantity / fee / accountId / 可选 occurredAt；返回 `Future<void>`。
  /// 【异常与调用方处理】批次数量不足、账户非法、SQL 失败均整体回滚并原样上抛。
  Future<void> sell({
    required int assetId,
    required double price,
    required double quantity,
    double fee = 0,
    required int accountId,
    DateTime? occurredAt,
  }) async {
    if (price <= 0) throw ArgumentError('卖出单价必须大于 0');
    if (quantity <= 0) throw ArgumentError('卖出数量必须大于 0');
    if (fee < 0) throw ArgumentError('手续费不能为负');
    final double net = price * quantity - fee;
    if (net <= 0) throw ArgumentError('卖出金额必须大于 0');
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _StockRows rows = await _read(txn, assetId);
        await _assertInvestmentAccount(txn, accountId, '到账');
        final double oldQty = _num(rows.sub['total_quantity']);
        if (quantity > oldQty + 1e-9) {
          throw ArgumentError('卖出数量不能超过剩余持股数');
        }
        final double cost = _num(rows.sub['cost_price']);
        final double oldTotal = _num(rows.sub['total_cost']);
        final double realized = net - cost * quantity;

        // ① 卖出记录。
        final int sellId = await dao.insert(
            txn, 'az_asset_stock_sell', _stamped(<String, Object?>{
          'asset_id': assetId,
          'sub_asset_id': rows.subId,
          'sell_price': _fmt(price, 6),
          'sell_quantity': quantity,
          'sell_fee': _fmt(fee, 2),
        }, at));

        // ② FIFO：按买入 id 从早到晚消耗还有剩余数量的批次。
        final List<Map<String, Object?>> batches = await txn.query(
          'az_asset_stock_buy',
          where: 'asset_id = ? AND remaining_quantity > 0',
          whereArgs: <Object?>[assetId],
          orderBy: 'id ASC',
        );
        double left = quantity;
        for (final Map<String, Object?> b in batches) {
          if (left <= 1e-9) break;
          final double remaining = _num(b['remaining_quantity']);
          final double take = remaining < left ? remaining : left;
          final int buyId = (b['id'] as num).toInt();
          await dao.insert(
              txn, 'az_asset_stock_sell_fill', _stamped(<String, Object?>{
            'asset_id': assetId,
            'sub_asset_id': rows.subId,
            'sell_id': sellId,
            'buy_id': buyId,
            'quantity': take,
          }, at));
          final double after = remaining - take;
          await dao.update(txn, 'az_asset_stock_buy', buyId, <String, Object?>{
            'remaining_quantity': after,
            'sell_state': after <= 1e-9 ? 'sold' : 'partial',
            'updated_at': at.millisecondsSinceEpoch,
          });
          left -= take;
        }
        if (left > 1e-9) {
          throw StateError('买入批次数量不足，无法按先进先出卖出');
        }

        // ③ 持仓汇总：成本价保持不变，总成本按加权成本结转已售部分。
        final double newQty = (oldQty - quantity) < 1e-9 ? 0 : oldQty - quantity;
        final double newTotal = (oldTotal - cost * quantity) < 1e-9
            ? 0
            : oldTotal - cost * quantity;
        await dao.update(txn, 'az_asset_stock', rows.subId, <String, Object?>{
          'total_quantity': newQty,
          'total_cost': _fmt(newTotal, 2),
          'updated_at': at.millisecondsSinceEpoch,
        });
        await dao.update(txn, 'az_assets', assetId, <String, Object?>{
          'total_gain': Money.addText(rows.main['total_gain'], realized),
          'updated_at': at.millisecondsSinceEpoch,
        });

        // ④ 卖出资金自动到账。
        await ledger.credit(
          txn,
          accountId: accountId,
          amount: net,
          entryType: AccountEntryType.assetSell,
          occurredAt: at,
          note: '卖出「${rows.name}」· ${_fmt(quantity, 0)} 股',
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

  /// 实时价由用户自己填，不联网查询；传 null 清空估值。
  /// 【所属模块】service/ledger · 股票交易
  /// 【实现功能】只更新次表 current_price 一列，不改成本价、持股数与任何流水。
  /// 【使用限制】price 必须 > 0 或为 null；只处理 A4。
  /// 【入参与结果】收 assetId 与 price；返回 `Future<void>`。
  /// 【异常与调用方处理】记录不存在抛 StateError；SQL 异常上抛并回滚。
  Future<void> updateCurrentPrice({
    required int assetId,
    double? price,
  }) async {
    if (price != null && price <= 0) {
      throw ArgumentError('实时价必须大于 0');
    }
    await uow.run(
      (DatabaseExecutor txn) async {
        final _StockRows rows = await _read(txn, assetId);
        await dao.update(txn, 'az_asset_stock', rows.subId, <String, Object?>{
          'current_price': price == null ? null : _fmt(price, 6),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        });
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 事务内读主表 + 次表，避免用到提交前的旧内存快照。
  Future<_StockRows> _read(DatabaseExecutor txn, int assetId) async {
    final List<Map<String, Object?>> mains = await txn.query(
      'az_assets',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (mains.isEmpty) throw StateError('股票记录不存在');
    if ((mains.first['asset_class'] as String?) != 'A4') {
      throw ArgumentError('该记录不是股票，不能执行股票交易');
    }
    final List<Map<String, Object?>> subs = await txn.query(
      'az_asset_stock',
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      limit: 1,
    );
    if (subs.isEmpty) throw StateError('股票次表不存在');
    return _StockRows(
      mains.first,
      subs.first,
      (subs.first['id'] as num).toInt(),
      (mains.first['name'] as String?) ?? '',
    );
  }

  Future<void> _assertInvestmentAccount(
    DatabaseExecutor txn,
    int id,
    String action,
  ) async {
    if (id <= 0) throw ArgumentError('请选择${action}账户');
    final List<Map<String, Object?>> rows = await txn.query(
      AccountDb.accountsTable,
      columns: <String>['kind', 'archived'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty ||
        rows.first['kind'] != AccountKind.investment.dbValue ||
        (rows.first['archived'] as int? ?? 0) != 0) {
      throw ArgumentError('${action}账户必须是可用的投资账户');
    }
  }

  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim()) ?? 0;
  }

  /// 定点小数文本：金额列是 TEXT，成本价保留 6 位，金额保留 2 位。
  static String _fmt(double v, int digits) {
    final String s = v.toStringAsFixed(digits);
    return s.contains('.')
        ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
        : s;
  }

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

class _StockRows {
  const _StockRows(this.main, this.sub, this.subId, this.name);

  final Map<String, Object?> main;
  final Map<String, Object?> sub;
  final int subId;
  final String name;
}
