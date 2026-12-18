import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/utils/money.dart';


/// 一笔买入批次的持股时长快照（只服务红利税分档，不参与展示成本价）。
/// 【入参与结果】构造收该批剩余股数与买入日；消费方只读。
class AzStockDividendBatch {
  const AzStockDividendBatch({
    required this.remainingQuantity,
    required this.boughtAt,
  });

  final double remainingQuantity;
  final DateTime boughtAt;
}

/// 分红计算所需的持仓事实（只读快照，不含任何方案判断）。
/// 【实现功能】把次表持仓与买入批次带到弹层，由 `breakdown` 委托唯一真源算结果。
/// 【使用限制】不可变；弹层不另算公式；批次只用于红利税按持股时长分档。
class AzStockDividendFacts {
  const AzStockDividendFacts({
    required this.quantity,
    required this.totalCost,
    required this.costPrice,
    required this.batches,
  });

  final double quantity;
  final double totalCost;
  final double costPrice;
  final List<AzStockDividendBatch> batches;

  /// 从共享账本现算持仓事实：弹层不读库、不复制公式。
  static AzStockDividendFacts of(AzData data, int assetId, AzRecord sub) =>
      AzStockDividendFacts(
        quantity: sub.money('total_quantity'),
        totalCost: sub.money('total_cost'),
        costPrice: sub.money('cost_price'),
        batches: <AzStockDividendBatch>[
          for (final AzRecord r in data.rowsOf('az_asset_stock_buy'))
            if (r.intOf('asset_id') == assetId &&
                r.money('remaining_quantity') > 0)
              AzStockDividendBatch(
                remainingQuantity: r.money('remaining_quantity'),
                boughtAt: DateTime.fromMillisecondsSinceEpoch(
                    r.intOf('created_at')),
              ),
        ],
      );

  /// 弹层构成行与写库都走这里，避免「展示一个数、落库另一个数」。
  AzStockDividendResult breakdown({
    required double cashPer10,
    required double transferPer10,
    required double bonusPer10,
    DateTime? at,
  }) =>
      AzStockTradeService.dividendOf(
        quantity: quantity,
        totalCost: totalCost,
        cashPer10: cashPer10,
        transferPer10: transferPer10,
        bonusPer10: bonusPer10,
        batches: batches,
        at: at,
      );
}

/// 分红计算结果（税前派息、红利税、到账、送转股数与摊薄成本价）。
class AzStockDividendResult {
  const AzStockDividendResult({
    required this.grossCash,
    required this.taxBase,
    required this.taxRate,
    required this.tax,
    required this.netCash,
    required this.transferShares,
    required this.bonusShares,
    required this.sharesAdded,
    required this.sharesAfter,
    required this.costPriceAfter,
  });

  final double grossCash;
  final double taxBase;
  final double taxRate;
  final double tax;
  final double netCash;
  final double transferShares;
  final double bonusShares;
  final double sharesAdded;
  final double sharesAfter;
  final double costPriceAfter;
}

/// A4 股票的交易动作入口：再次买入 / 卖出 / 分红 / 更新实时价。
///
/// 【两套成本并存，别混】
///  · 展示成本价 `cost_price`＝加权平均成本＝（累计买入金额＋累计手续费）/累计买入股数；
///    **只在买入时重算，卖出不重算**（卖出后剩余持股仍沿用该成本价）。
///  · 批次表 `az_asset_stock_buy` / `sell_fill` 按买入时间先进先出消耗，
///    每批保留自己的买入价与剩余数量，**只用于红利税归属可计算**，不改展示成本价。
///
/// 【所属模块】service/ledger · 股票交易
/// 【实现功能】再次买入按加权平均重算成本价并写买入批次；卖出按 FIFO 消耗批次、写卖出与分摊记录、资金自动划入绑定账户；分红按每 10 股方案算税后到账、送转股数与摊薄成本价；实时价由用户填写。全部动作与账户流水同处一个 UnitOfWork.run。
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

  /// IF-Z05：按每 10 股方案算本次分红结果（唯一真源，弹层构成行与写库共用）。
  /// 【所属模块】service/ledger · 股票分红
  /// 【实现功能】由持仓股数 / 总成本 / 三项每 10 股输入与买入批次持股时长算出：
  ///             税前派息、红利税与税后到账、送转新增股数、分红后股数与摊薄成本价。
  /// 【使用限制】纯计算、不读库、不校验方案合法性；金额按分向下截断；
  ///             送转股数按整股向下取整（零碎股不送）；现金分红不冲减总成本，
  ///             送转只摊薄成本价；红利税按分红日各批次持股时长分档加权预扣，
  ///             不模拟券商「卖出时补缴」。
  /// 【入参与结果】收持仓事实 / 每 10 股派息(含税) / 转增 / 送股 / 批次 / 分红日；返回 AzStockDividendResult。
  /// 【异常与调用方处理】不抛异常；持仓为 0 时各项按 0，由服务层兜必填校验。
  static AzStockDividendResult dividendOf({
    required double quantity,
    required double totalCost,
    required double cashPer10,
    required double transferPer10,
    required double bonusPer10,
    required List<AzStockDividendBatch> batches,
    DateTime? at,
  }) {
    final DateTime now = at ?? DateTime.now();
    final double qty = quantity <= 0 ? 0 : quantity;
    // 每 10 股派 X 元（含税）：现金按持仓等比折算，截到分。
    final double grossCash = _floor2(qty / 10 * cashPer10);
    // 送转按整股向下取整，零碎股不送（A 股实际到账口径）。
    final double transferShares = (qty / 10 * transferPer10).floorToDouble();
    final double bonusShares = (qty / 10 * bonusPer10).floorToDouble();
    final double sharesAdded = transferShares + bonusShares;
    final double sharesAfter = qty + sharesAdded;
    // 税基 = 现金派息 + 送红股按面值 1 元/股视同股息；资本公积转增不计税。
    final double taxBase = grossCash + bonusShares;
    double weight = 0;
    double rateSum = 0;
    for (final AzStockDividendBatch b in batches) {
      if (b.remainingQuantity <= 0) continue;
      final int months = _heldMonths(b.boughtAt, now);
      final double rate = months < 1 ? 0.2 : (months < 12 ? 0.1 : 0);
      weight += b.remainingQuantity;
      rateSum += b.remainingQuantity * rate;
    }
    // 持股 ≤1 个月 20%、≤1 年 10%、>1 年免征；多批次按剩余股数加权。
    final double taxRate = weight <= 0 ? 0 : rateSum / weight;
    final double tax = _floor2(taxBase * taxRate);
    final double netCash =
        grossCash - tax <= 0 ? 0 : _floor2(grossCash - tax);
    // 送转不增加总成本，只按新股数摊薄成本价。
    final double costPriceAfter =
        sharesAfter <= 0 ? 0 : totalCost / sharesAfter;
    return AzStockDividendResult(
      grossCash: grossCash,
      taxBase: taxBase,
      taxRate: taxRate,
      tax: tax,
      netCash: netCash,
      transferShares: transferShares,
      bonusShares: bonusShares,
      sharesAdded: sharesAdded,
      sharesAfter: sharesAfter,
      costPriceAfter: costPriceAfter,
    );
  }

  /// 买入日到分红日的整月数：不足一整月按 0，供差别化红利税分档。
  static int _heldMonths(DateTime boughtAt, DateTime now) {
    int months = (now.year - boughtAt.year) * 12 + now.month - boughtAt.month;
    if (now.day < boughtAt.day) months--;
    return months < 0 ? 0 : months;
  }

  static double _floor2(double v) => (v * 100 + 1e-6).floorToDouble() / 100;

  /// 方案文案：只列非零项，历史记录与账户流水备注共用。
  static String dividendMethodText(
    double cashPer10,
    double transferPer10,
    double bonusPer10,
  ) =>
      <String>[
        if (cashPer10 > 0) '10派${cashPer10.toStringAsFixed(2)}元(含税)',
        if (transferPer10 > 0) '10转${_fmt(transferPer10, 0)}股',
        if (bonusPer10 > 0) '10送${_fmt(bonusPer10, 0)}股',
      ].join('/');

  /// 登记一次股票分红：用户填每 10 股方案，软件按真实规则算出到账与持仓。
  /// 【所属模块】service/ledger · 股票分红
  /// 【实现功能】同事务写分红记录、把送转股按批次剩余数量比例分摊回买入批次、
  ///             写回次表股数 / 摊薄成本价 / 确认收入 / 累计红利税与主表收益，
  ///             税后现金写一条 income 入账到 K4 投资账户。
  /// 【使用限制】只处理 asset_class='A4'；三项至少一项 > 0；到账账户必须是可用 K4 投资账户；
  ///             批次总量须与持仓一致；不联网取分红方案、不生成未来待办。
  /// 【入参与结果】收 assetId / 每 10 股派息(含税) / 转增 / 送股 / 账户 id / 可选分红日；返回 Future<void>。
  /// 【异常与调用方处理】任一步校验或 SQL 失败整体回滚；异常原样上抛。
  Future<void> dividend({
    required int assetId,
    required double cashPer10,
    required double transferPer10,
    required double bonusPer10,
    required int accountId,
    DateTime? occurredAt,
  }) async {
    if (cashPer10 < 0 || transferPer10 < 0 || bonusPer10 < 0) {
      throw ArgumentError('每 10 股方案不能填负数');
    }
    if (cashPer10 == 0 && transferPer10 == 0 && bonusPer10 == 0) {
      throw ArgumentError('请填写每 10 股派息 / 转增 / 送股至少一项');
    }
    final DateTime at = occurredAt ?? DateTime.now();
    await uow.run(
      (DatabaseExecutor txn) async {
        final _StockRows rows = await _read(txn, assetId);
        await _assertInvestmentAccount(txn, accountId, '分红到账');
        final double qty = _num(rows.sub['total_quantity']);
        if (qty <= 0) throw StateError('这笔股票已无持仓，不能登记分红');
        final List<Map<String, Object?>> batchRows = await txn.query(
          'az_asset_stock_buy',
          where: 'asset_id = ? AND remaining_quantity > 0',
          whereArgs: <Object?>[assetId],
          orderBy: 'id ASC',
        );
        final List<AzStockDividendBatch> batches = <AzStockDividendBatch>[
          for (final Map<String, Object?> b in batchRows)
            AzStockDividendBatch(
              remainingQuantity: _num(b['remaining_quantity']),
              boughtAt: DateTime.fromMillisecondsSinceEpoch(
                  (b['created_at'] as num?)?.toInt() ?? 0),
            ),
        ];
        double batchQty = 0;
        for (final AzStockDividendBatch b in batches) {
          batchQty += b.remainingQuantity;
        }
        if ((batchQty - qty).abs() > 1e-6) {
          throw StateError('买入批次数量与持仓不符，不能登记送转');
        }
        // 唯一真源：弹层看到的结果与这里写库的各段金额同源。
        final AzStockDividendResult r = AzStockDividendFacts(
          quantity: qty,
          totalCost: _num(rows.sub['total_cost']),
          costPrice: _num(rows.sub['cost_price']),
          batches: batches,
        ).breakdown(
          cashPer10: cashPer10,
          transferPer10: transferPer10,
          bonusPer10: bonusPer10,
          at: at,
        );
        final String method = dividendMethodText(
            cashPer10, transferPer10, bonusPer10);
        final int dividendId = await dao.insert(
            txn, 'az_asset_stock_dividend',
            _stamped(<String, Object?>{
              'asset_id': assetId,
              'sub_asset_id': rows.subId,
              'dividend_method': method,
              'dividend_cash': _fmt(r.netCash, 2),
            }, at));

        // 送转股按各批次剩余数量比例分摊回去，FIFO 卖出时批次才够消耗；
        // 尾差放最后一批，历史买入记录的 buy_quantity 保持原值不动。
        double left = r.sharesAdded;
        for (int i = 0; i < batchRows.length; i++) {
          final Map<String, Object?> b = batchRows[i];
          final double remaining = _num(b['remaining_quantity']);
          final double add = i == batchRows.length - 1
              ? left
              : (r.sharesAdded * remaining / qty).floorToDouble();
          left -= add;
          if (add <= 0 && i != batchRows.length - 1) continue;
          await dao.update(
              txn, 'az_asset_stock_buy', (b['id'] as num).toInt(),
              <String, Object?>{
                'remaining_quantity': remaining + add,
                'updated_at': at.millisecondsSinceEpoch,
              });
        }

        await dao.update(txn, 'az_asset_stock', rows.subId, <String, Object?>{
          'total_quantity': r.sharesAfter,
          'cost_price': _fmt(r.costPriceAfter, 6),
          'confirmed_income':
              Money.addText(rows.sub['confirmed_income'], r.grossCash),
          'total_dividend_tax':
              Money.addText(rows.sub['total_dividend_tax'], r.tax),
          'updated_at': at.millisecondsSinceEpoch,
        });
        if (r.netCash > 0) {
          await dao.update(txn, 'az_assets', assetId, <String, Object?>{
            'total_gain': Money.addText(rows.main['total_gain'], r.netCash),
            'updated_at': at.millisecondsSinceEpoch,
          });
          await ledger.credit(
            txn,
            accountId: accountId,
            amount: r.netCash,
            entryType: AccountEntryType.income,
            occurredAt: at,
            note: '分红到账「${rows.name}」· $method',
            refType: 'income',
            refId: dividendId,
          );
        }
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
