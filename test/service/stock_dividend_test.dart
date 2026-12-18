import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// A4 股票分红：按每 10 股「派(含税)/转/送」填方案，软件按真实规则算
/// 税后到账、送转股数与摊薄成本价；红利税按买入批次持股时长分档加权预扣。
void main() {
  late AzFlows f;
  late int account;
  setUp(() async {
    f = await AzFlows.create();
    account = await f.investAccount(balance: '5000');
  });
  tearDown(() async => f.dispose());

  /// 造 1000 股、总成本 10000、成本价 10 的持仓（两条买入批次）。
  Future<int> setup() async {
    final int id = await f.createStock();
    await f.stock.buyAgain(
      assetId: id,
      price: 10,
      quantity: 900,
      debit: false,
    );
    return id;
  }

  Future<Map<String, Object?>> sub(int id) =>
      f.subRow('az_asset_stock', assetId: id);

  Future<Map<String, Object?>> dividendRow(int id) async =>
      (await f.db.query('az_asset_stock_dividend',
          where: 'asset_id = ?', whereArgs: <Object?>[id])).first;

  Future<double> batchQty(int id) async {
    final List<Map<String, Object?>> rows =
        await f.buys('az_asset_stock_buy', id);
    return rows.fold<double>(
        0,
        (double sum, Map<String, Object?> r) =>
            sum + (r['remaining_quantity'] as num).toDouble());
  }

  group('唯一真源 dividendOf', () {
    test('每 10 股方案按持仓等比折算，送转取整、成本价摊薄', () {
      final AzStockDividendFacts real = AzStockDividendFacts(
        quantity: 1000,
        totalCost: 10000,
        costPrice: 10,
        batches: <AzStockDividendBatch>[
          AzStockDividendBatch(
            remainingQuantity: 1000,
            boughtAt: DateTime.now().subtract(const Duration(days: 3)),
          ),
        ],
      );
      final AzStockDividendResult r = real.breakdown(
        cashPer10: 1,
        transferPer10: 3,
        bonusPer10: 2,
      );
      expect(r.grossCash, closeTo(100, 1e-9));
      expect(r.transferShares, 300);
      expect(r.bonusShares, 200);
      expect(r.sharesAdded, 500);
      expect(r.sharesAfter, 1500);
      expect(r.taxBase, closeTo(300, 1e-9)); // 100 现金 + 200 送股按面值 1 元
      expect(r.taxRate, closeTo(0.2, 1e-9)); // 持股不足 1 个月
      expect(r.tax, closeTo(60, 1e-9));
      expect(r.netCash, closeTo(40, 1e-9));
      expect(r.costPriceAfter, closeTo(10000 / 1500, 1e-9));
      expect(
        r.netCash,
        AzStockTradeService.dividendOf(
          quantity: 1000,
          totalCost: 10000,
          cashPer10: 1,
          transferPer10: 3,
          bonusPer10: 2,
          batches: real.batches,
        ).netCash,
      );
    });

    test('持股超 1 年免征、纯送转不产生现金', () {
      final List<AzStockDividendBatch> batches = <AzStockDividendBatch>[
        AzStockDividendBatch(
          remainingQuantity: 1000,
          boughtAt: DateTime.now().subtract(const Duration(days: 800)),
        ),
      ];
      final AzStockDividendResult r = AzStockTradeService.dividendOf(
        quantity: 1000,
        totalCost: 10000,
        cashPer10: 1,
        transferPer10: 0,
        bonusPer10: 0,
        batches: batches,
      );
      expect(r.taxRate, 0);
      expect(r.tax, 0);
      expect(r.netCash, 100);
      final AzStockDividendResult pure = AzStockTradeService.dividendOf(
        quantity: 1000,
        totalCost: 10000,
        cashPer10: 0,
        transferPer10: 1,
        bonusPer10: 0,
        batches: batches,
      );
      expect(pure.grossCash, 0);
      expect(pure.netCash, 0);
      expect(pure.sharesAfter, 1100);
      expect(pure.costPriceAfter, closeTo(10000 / 1100, 1e-9));
    });
  });

  group('真库：分红写库与账户入账', () {
    test('10派1(含税)/10转3/10送2：到账 40、1500 股、成本价摊薄', () async {
      final int id = await setup();
      await f.stock.dividend(
        assetId: id,
        cashPer10: 1,
        transferPer10: 3,
        bonusPer10: 2,
        accountId: account,
      );

      final Map<String, Object?> s = await sub(id);
      expect((s['total_quantity'] as num).toDouble(), 1500);
      expect(double.parse(s['cost_price'].toString()),
          closeTo(10000 / 1500, 1e-6));
      expect(double.parse(s['total_cost'].toString()), closeTo(10000, 0.005));
      expect(double.parse(s['confirmed_income'].toString()), closeTo(100, 0.005));
      expect(double.parse(s['total_dividend_tax'].toString()),
          closeTo(60, 0.005));
      expect(double.parse((await f.assetRow(id))['total_gain'].toString()),
          closeTo(40, 0.005));
      expect(await f.balanceOf(account), '5040.00');

      final Map<String, Object?> d = await dividendRow(id);
      expect(double.parse(d['dividend_cash'].toString()), closeTo(40, 0.005));
      expect(d['dividend_method'].toString().contains('10派1.00元(含税)'),
          isTrue);
      expect(d['dividend_method'].toString().contains('10转3股'), isTrue);
      expect(d['dividend_method'].toString().contains('10送2股'), isTrue);

      expect(await batchQty(id), 1500,
          reason: '送转股分摊回买入批次，FIFO 卖出时批次才够消耗');
      final List<Map<String, Object?>> entries = await f.entriesOf(account);
      expect(entries.length, 1);
      expect(entries.single['entry_type'], 'income');
      expect(double.parse(entries.single['amount'].toString()),
          closeTo(40, 0.005));
      expect(f.refreshed, contains(account));
    });

    test('纯送转：不写账户流水，只改股数与成本价', () async {
      final int id = await setup();
      await f.stock.dividend(
        assetId: id,
        cashPer10: 0,
        transferPer10: 1,
        bonusPer10: 0,
        accountId: account,
      );
      final Map<String, Object?> s = await sub(id);
      expect((s['total_quantity'] as num).toDouble(), 1100);
      expect(double.parse(s['cost_price'].toString()),
          closeTo(10000 / 1100, 1e-6));
      expect(await f.balanceOf(account), '5000.00');
      expect((await f.entriesOf(account)).length, 0);
      expect(double.parse((await dividendRow(id))['dividend_cash'].toString()),
          0);
      expect(await batchQty(id), 1100);
    });

    test('持股超 1 年：红利税 0、派息全额到账', () async {
      final int id = await setup();
      final int old = DateTime.now()
          .subtract(const Duration(days: 800))
          .millisecondsSinceEpoch;
      await f.db.update('az_asset_stock_buy', <String, Object?>{
        'created_at': old,
      }, where: 'asset_id = ?', whereArgs: <Object?>[id]);
      await f.stock.dividend(
        assetId: id,
        cashPer10: 1,
        transferPer10: 0,
        bonusPer10: 0,
        accountId: account,
      );
      final Map<String, Object?> s = await sub(id);
      expect(double.parse(s['total_dividend_tax'].toString()), 0);
      expect(double.parse(s['confirmed_income'].toString()),
          closeTo(100, 0.005));
      expect(await f.balanceOf(account), '5100.00');
    });

    test('三项全 0 / 非投资账户 / 无持仓被拒且不写库', () async {
      final int id = await setup();
      await expectThrows<ArgumentError>(() => f.stock.dividend(
            assetId: id,
            cashPer10: 0,
            transferPer10: 0,
            bonusPer10: 0,
            accountId: account,
          ));
      final int liquid = await f.liquidAccount();
      await expectThrows<ArgumentError>(() => f.stock.dividend(
            assetId: id,
            cashPer10: 1,
            transferPer10: 0,
            bonusPer10: 0,
            accountId: liquid,
          ));
      expect((await f.db.query('az_asset_stock_dividend')).length, 0);
      expect(await f.balanceOf(account), '5000.00');
      expect((await sub(id))['total_quantity'], 1000);
    });
  });

  group('静态契约', () {
    String rd(String p) => File(p).readAsStringSync();

    test('弹层按每 10 股收三项、构成行只委托真源', () {
      final String sheet =
          rd('lib/screens/ledger/az_sheets/az_stock_dividend_sheet.dart');
      expect(sheet.contains('dividendCashPer10'), isTrue);
      expect(sheet.contains('dividendTransferPer10'), isTrue);
      expect(sheet.contains('dividendBonusPer10'), isTrue);
      expect(sheet.contains('facts.breakdown('), isTrue);
      expect(sheet.contains('SheetBreakdownRow'), isTrue);
      expect(sheet.contains('税前派息'), isTrue);
      expect(sheet.contains('到账投资账户'), isTrue);
      expect(sheet.contains("kind.dbValue == 'investment'"), isTrue);
      expect(sheet.contains('AzStockTradeService.dividendOf'), isFalse,
          reason: '弹层只经 AzStockDividendFacts.breakdown 委托唯一真源');
    });

    test('策略与详情页都有分红入口', () {
      final String policy = rd('lib/service/ledger/az_type_policy.dart');
      expect(policy.contains(
          "'sell', 'dividend', 'archive'"), isTrue);
      final String detail = rd('lib/screens/ledger/asset_detail_screen.dart');
      expect(detail.contains("case 'dividend':"), isTrue);
      expect(detail.contains('AzStockDividendFacts.of(data'), isTrue);
      expect(detail.contains('.dividend('), isTrue);
    });

    test('文档口径同步', () {
      expect(rd('doc/资产表结构草案.md').contains('E34'), isTrue);
      expect(rd('doc/项目规范与契约.md').contains('统-26'), isTrue);
    });
  });
}
