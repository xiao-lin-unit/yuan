import 'package:flutter_test/flutter_test.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 服务层：A7 房产「出租 / 卖出」——页面详情页的经营动作入口。
///
/// 锁的是账务契约：出租把钱转入流动账户并把收益累加进 total_gain、
/// 卖出按当前估值整笔处置并软删主表、房产不允许在旧资产下再次买入。
void main() {
  late AzFlows f;
  late int account;

  setUp(() async {
    f = await AzFlows.create();
    account = await f.liquidAccount(balance: '10000');
  });
  tearDown(() async => f.dispose());

  test('出租：钱进流动账户、收益累加 total_gain、留一条 rent 记录', () async {
    final int id = await f.createProperty();

    await f.physical.record(
      assetId: id,
      kind: 'rent',
      amount: 3000,
      accountId: account,
    );

    expect(await f.balanceOf(account), '13000.00');

    final Map<String, Object?> main = await f.assetRow(id);
    expect(double.parse(main['total_gain'].toString()), closeTo(3000, 0.001));

    final List<Map<String, Object?>> records = await f.db.query(
      'az_asset_trade_record',
      where: 'asset_id = ?',
      whereArgs: <Object?>[id],
    );
    expect(records.length, 1);
    expect(records.single['kind'], 'rent');
    expect(records.single['asset_class'], 'A7');
    expect(double.parse(records.single['amount'].toString()), 3000);
    expect(records.single['account_id'], account);

    final List<Map<String, Object?>> entries = await f.entriesOf(account);
    expect(entries.length, 1);
    expect(entries.single['entry_type'], 'income');
    expect(entries.single['direction'], 'in');
    expect(double.parse(entries.single['amount'].toString()), 3000);
    // 出租只改收益与资金，不改估值。
    expect(
      double.parse(
        (await f.subRow('az_asset_property', assetId: id))['current_value']
            .toString(),
      ),
      2500000,
    );
  });

  test('卖出：按成交价整笔到账并软删主表，不再出现在资产列表', () async {
    final int id = await f.createProperty();
    await f.physical.record(
      assetId: id,
      kind: 'rent',
      amount: 3000,
      accountId: account,
    );

    // 房产卖出金额由页面按成交价填写（策略未声明「按估值卖出」，
    // 只有生意 A10 才以次表估值作为真源）。
    await f.physical.record(
      assetId: id,
      kind: 'sell',
      amount: 2500000,
      accountId: account,
    );

    expect(await f.balanceOf(account), '2513000.00');
    final Map<String, Object?> main = await f.assetRow(id);
    expect(main['deleted_at'], isNotNull, reason: '一套房不能卖一半，卖出即软删');
    expect(main['delete_reason'], contains('卖出'));

    final Map<String, Object?> sub =
        await f.subRow('az_asset_property', assetId: id);
    expect(
      double.parse(sub['current_value'].toString()),
      2500000,
      reason: '卖出不改估值，历史仍可追溯',
    );

    final List<Map<String, Object?>> entries = await f.entriesOf(account);
    expect(entries.last['entry_type'], 'asset_sell');
    expect(double.parse(entries.last['amount'].toString()), 2500000);

    // 已处置资产不能再登记交易。
    await expectThrows<StateError>(
      () => f.physical.record(
        assetId: id,
        kind: 'rent',
        amount: 100,
        accountId: account,
      ),
    );
  });

  test('房产不允许「再次买入」：每次买入都应是新资产', () async {
    final int id = await f.createProperty();
    await expectThrows<ArgumentError>(
      () => f.physical.record(
        assetId: id,
        kind: 'buy',
        amount: 100000,
        accountId: account,
      ),
    );
    expect(await f.balanceOf(account), '10000', reason: '被拒后余额不动');
    expect(await f.countRows('az_asset_trade_record'), 0);
  });

  test('金额与账户校验：0 金额、非储蓄账户都拒绝且无副作用', () async {
    final int id = await f.createProperty();
    final int invest = await f.investAccount();

    await expectThrows<ArgumentError>(
      () => f.physical.record(
        assetId: id,
        kind: 'rent',
        amount: 0,
        accountId: account,
      ),
    );
    await expectThrows<ArgumentError>(
      () => f.physical.record(
        assetId: id,
        kind: 'rent',
        amount: 100,
        accountId: invest,
      ),
    );
    // 未登记的动作类型
    await expectThrows<ArgumentError>(
      () => f.physical.record(
        assetId: id,
        kind: 'borrow',
        amount: 100,
        accountId: account,
      ),
    );

    expect(await f.balanceOf(account), '10000', reason: '被拒后余额不动');
    expect(await f.countRows('az_asset_trade_record'), 0);
    expect(await f.entriesOf(account), isEmpty);
  });
}
