import 'package:flutter_test/flutter_test.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 服务层：A5 基金「再次买入 / 卖出 / 改净值」——页面详情页的买卖入口。
///
/// 锁的是账务契约：申购份额 =（金额 − 手续费）/ 净值、成本净值按加权重算、
/// 赎回按净额到账并结转已售成本、份额清空时总成本必须归零。
void main() {
  late AzFlows f;
  late int account;

  setUp(() async {
    f = await AzFlows.create();
    account = await f.liquidAccount(balance: '5000');
  });
  tearDown(() async => f.dispose());

  test('再次买入：按金额与费率算份额，成本净值加权重算', () async {
    final int id = await f.createFund();
    Map<String, Object?> sub = await f.subRow('az_asset_fund', assetId: id);
    expect((sub['quantity'] as num).toDouble(), 1000);
    expect(double.parse(sub['total_cost'].toString()), 1500);

    await f.fund.buyAgain(
      assetId: id,
      nav: 2,
      amount: 1000,
      feeRate: 0.015,
      debit: true,
      accountId: account,
    );

    sub = await f.subRow('az_asset_fund', assetId: id);
    // (1000 − 15) / 2 = 492.5 份
    expect((sub['quantity'] as num).toDouble(), closeTo(1492.5, 1e-6));
    expect(double.parse(sub['total_cost'].toString()), closeTo(2500, 0.001));
    // 2500 / 1492.5 = 1.675042…
    expect(double.parse(sub['cost_nav'].toString()), closeTo(1.675042, 1e-6));
    expect(double.parse(sub['current_nav'].toString()), closeTo(2, 1e-6));
    expect(await f.balanceOf(account), '4000.00');

    expect(await f.buys('az_asset_fund_buy', id), hasLength(2));
    expect(f.refreshed, contains(account));
  });

  test('卖出：FIFO 分摊、结转已售成本、净额到账', () async {
    final int id = await f.createFund();
    await f.fund.buyAgain(
      assetId: id,
      nav: 2,
      amount: 1000,
      feeRate: 0.015,
      debit: true,
      accountId: account,
    );

    await f.fund.sell(
      assetId: id,
      nav: 2,
      quantity: 500,
      redemptionFee: 1,
      accountId: account,
    );

    final Map<String, Object?> sub = await f.subRow('az_asset_fund', assetId: id);
    expect((sub['quantity'] as num).toDouble(), closeTo(992.5, 1e-6));
    // 2500 − 1.675042 × 500 = 1662.48
    expect(double.parse(sub['total_cost'].toString()), closeTo(1662.48, 0.011));
    expect(
      double.parse(sub['total_redemption_fee'].toString()),
      closeTo(1, 0.001),
    );
    // 确认收入 = 赎回净额
    expect(double.parse(sub['confirmed_income'].toString()), closeTo(999, 0.001));

    // 999 − 1.675042 × 500 = 161.48
    final Map<String, Object?> main = await f.assetRow(id);
    expect(double.parse(main['total_gain'].toString()), closeTo(161.48, 0.02));

    expect(await f.balanceOf(account), '4999.00');
    expect(
      await f.countRows('az_asset_fund_sell_fill', where: 'asset_id = ?', args: <Object?>[id]),
      1,
    );
  });

  test('全部赎回：份额与总成本归零，不留舍入尾巴', () async {
    final int id = await f.createFund();
    await f.fund.sell(
      assetId: id,
      nav: 1.6,
      quantity: 1000,
      accountId: account,
    );

    final Map<String, Object?> sub = await f.subRow('az_asset_fund', assetId: id);
    expect((sub['quantity'] as num).toDouble(), 0);
    expect(double.parse(sub['total_cost'].toString()), 0);
    expect(await f.balanceOf(account), '6600.00');
  });

  test('卖出份额超过持仓被拒，无副作用', () async {
    final int id = await f.createFund();
    await expectThrows<ArgumentError>(
      () => f.fund.sell(
        assetId: id,
        nav: 1.6,
        quantity: 5000,
        accountId: account,
      ),
    );
    final Map<String, Object?> sub = await f.subRow('az_asset_fund', assetId: id);
    expect((sub['quantity'] as num).toDouble(), 1000);
    expect(await f.balanceOf(account), '5000', reason: '被拒后余额不动');
    expect(await f.entriesOf(account), isEmpty);
  });

  test('到账账户必须是流动资金账户：投资账户被拒', () async {
    final int id = await f.createFund();
    final int invest = await f.investAccount();
    await expectThrows<ArgumentError>(
      () => f.fund.sell(
        assetId: id,
        nav: 1.6,
        quantity: 100,
        accountId: invest,
      ),
    );
    expect(await f.entriesOf(invest), isEmpty);
  });

  test('参数校验：净值 / 金额 / 费率', () async {
    final int id = await f.createFund();
    await expectThrows<ArgumentError>(
      () => f.fund.buyAgain(
        assetId: id,
        nav: 0,
        amount: 100,
        feeRate: 0,
        debit: false,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.fund.buyAgain(
        assetId: id,
        nav: 1,
        amount: 0,
        feeRate: 0,
        debit: false,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.fund.buyAgain(
        assetId: id,
        nav: 1,
        amount: 100,
        feeRate: 1,
        debit: false,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.fund.sell(
        assetId: id,
        nav: 0,
        quantity: 100,
        accountId: account,
      ),
    );
    expect(await f.buys('az_asset_fund_buy', id), hasLength(1));
    expect(await f.entriesOf(account), isEmpty);
  });

  test('更新当前净值只改估值列', () async {
    final int id = await f.createFund();
    await f.fund.updateCurrentNav(assetId: id, nav: 1.8);
    final Map<String, Object?> sub = await f.subRow('az_asset_fund', assetId: id);
    expect(double.parse(sub['current_nav'].toString()), closeTo(1.8, 1e-6));
    expect((sub['quantity'] as num).toDouble(), 1000);
    expect(double.parse(sub['total_cost'].toString()), 1500);
    expect(await f.entriesOf(account), isEmpty);
  });
}
