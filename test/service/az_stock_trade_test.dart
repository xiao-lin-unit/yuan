import 'package:flutter_test/flutter_test.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 服务层：A4 股票「再次买入 / 卖出 / 改实时价」——页面详情页的买卖入口。
///
/// 锁的是账务契约：加权成本只在买入时重算、卖出按 FIFO 消耗批次、
/// 卖出收益进主表 total_gain、资金按净额进出投资账户、失败整体回滚。
void main() {
  late AzFlows f;
  late int account;

  setUp(() async {
    f = await AzFlows.create();
    account = await f.investAccount(balance: '5000');
  });
  tearDown(() async => f.dispose());

  Future<String> stockField(int assetId, String column) async =>
      (await f.subRow('az_asset_stock', assetId: assetId))[column].toString();

  test('再次买入：加权成本、批次与账户出账同事务落库', () async {
    final int id = await f.createStock();
    expect(double.parse(await stockField(id, 'total_quantity')), 100);
    expect(double.parse(await stockField(id, 'total_cost')), 1000);

    await f.stock.buyAgain(
      assetId: id,
      price: 12,
      quantity: 100,
      fee: 5,
      debit: true,
      accountId: account,
    );

    final Map<String, Object?> sub =
        await f.subRow('az_asset_stock', assetId: id);
    expect((sub['total_quantity'] as num).toDouble(), 200);
    // (1000 + 1200 + 5) / 200
    expect(double.parse(sub['cost_price'].toString()), closeTo(11.025, 1e-6));
    expect(double.parse(sub['total_cost'].toString()), closeTo(2205, 0.001));
    expect(
      double.parse(sub['total_commission'].toString()),
      closeTo(5, 0.001),
    );
    expect(await f.balanceOf(account), '3795.00');

    final List<Map<String, Object?>> batches =
        await f.buys('az_asset_stock_buy', id);
    expect(batches.length, 2, reason: '每次买入都要留一条可追溯批次');
    expect((batches.last['remaining_quantity'] as num).toDouble(), 100);

    expect(f.refreshed, contains(account));
  });

  test('卖出：FIFO 消耗最早批次，收益进 total_gain，资金回投资账户', () async {
    final int id = await f.createStock();
    await f.stock.buyAgain(
      assetId: id,
      price: 12,
      quantity: 100,
      fee: 5,
      debit: true,
      accountId: account,
    );

    await f.stock.sell(
      assetId: id,
      price: 15,
      quantity: 50,
      fee: 2,
      accountId: account,
    );

    final Map<String, Object?> sub =
        await f.subRow('az_asset_stock', assetId: id);
    expect((sub['total_quantity'] as num).toDouble(), 150);
    expect(double.parse(sub['total_cost'].toString()), closeTo(1653.75, 0.001));
    // 成本价卖出不重算。
    expect(double.parse(sub['cost_price'].toString()), closeTo(11.025, 1e-6));

    // 748 − 11.025 × 50 = 196.75
    final Map<String, Object?> main = await f.assetRow(id);
    expect(double.parse(main['total_gain'].toString()), closeTo(196.75, 0.001));
    expect(await f.balanceOf(account), '4543.00');

    final List<Map<String, Object?>> batches =
        await f.buys('az_asset_stock_buy', id);
    expect((batches.first['remaining_quantity'] as num).toDouble(), 50);
    expect(batches.first['sell_state'], 'partial');
    expect(
      await f.countRows('az_asset_stock_sell_fill', where: 'asset_id = ?', args: <Object?>[id]),
      1,
    );
  });

  test('清仓：份额与总成本归零，批次全部标记 sold', () async {
    final int id = await f.createStock();
    await f.stock.sell(
      assetId: id,
      price: 10,
      quantity: 100,
      accountId: account,
    );

    final Map<String, Object?> sub =
        await f.subRow('az_asset_stock', assetId: id);
    expect((sub['total_quantity'] as num).toDouble(), 0);
    expect(double.parse(sub['total_cost'].toString()), 0);
    expect((await f.assetRow(id))['archived'], 0, reason: '卖光不等于归档');

    final List<Map<String, Object?>> batches =
        await f.buys('az_asset_stock_buy', id);
    expect(batches.single['sell_state'], 'sold');
    expect(await f.balanceOf(account), '6000.00');
  });

  test('卖出超过持股被拒，且不留下任何副作用', () async {
    final int id = await f.createStock();
    final String beforeBalance = await f.balanceOf(account);

    await expectThrows<ArgumentError>(
      () => f.stock.sell(
        assetId: id,
        price: 15,
        quantity: 999,
        accountId: account,
      ),
    );

    final Map<String, Object?> sub =
        await f.subRow('az_asset_stock', assetId: id);
    expect((sub['total_quantity'] as num).toDouble(), 100);
    expect(await f.balanceOf(account), beforeBalance);
    expect(await f.countRows('az_asset_stock_sell'), 0);
    expect(await f.entriesOf(account), isEmpty);
  });

  test('到账账户必须是投资账户：储蓄账户被拒', () async {
    final int id = await f.createStock();
    final int liquid = await f.liquidAccount();
    await expectThrows<ArgumentError>(
      () => f.stock.sell(
        assetId: id,
        price: 10,
        quantity: 10,
        accountId: liquid,
      ),
    );
    expect((await f.entriesOf(liquid)), isEmpty);
  });

  test('买卖参数校验：单价 / 数量 / 手续费', () async {
    final int id = await f.createStock();
    await expectThrows<ArgumentError>(
      () => f.stock.buyAgain(
        assetId: id,
        price: 0,
        quantity: 10,
        debit: false,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.stock.buyAgain(
        assetId: id,
        price: 10,
        quantity: 0,
        debit: false,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.stock.buyAgain(
        assetId: id,
        price: 10,
        quantity: 10,
        fee: -1,
        debit: false,
      ),
    );
    // 无论哪一项失败，账户与批次都不得变化。
    expect(await f.buys('az_asset_stock_buy', id), hasLength(1));
    expect(await f.entriesOf(account), isEmpty);
  });

  test('更新实时价只改估值列，不动成本与流水', () async {
    final int id = await f.createStock();
    await f.stock.updateCurrentPrice(assetId: id, price: 13.5);
    final Map<String, Object?> sub =
        await f.subRow('az_asset_stock', assetId: id);
    expect(double.parse(sub['current_price'].toString()), closeTo(13.5, 1e-6));
    expect(double.parse(sub['cost_price'].toString()), closeTo(10, 1e-6));
    expect((sub['total_quantity'] as num).toDouble(), 100);
    expect(await f.entriesOf(account), isEmpty);

    await expectThrows<ArgumentError>(
      () => f.stock.updateCurrentPrice(assetId: id, price: 0),
    );
  });
}
