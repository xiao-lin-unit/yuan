import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';

import '../support/db_harness.dart';

/// 地基：资产查重口径 —— 只有股票 / 基金按「同类型 + 同编码」判重，
/// 其他资产（房产 / 车辆 / 生意…）同名是合法事实。
void main() {
  late Database db;
  late UnitOfWork uow;
  late AzController catalog;
  late AzWriteController writer;

  final AzTypeSpec stock = AzSchema.byCode('A4')!;
  final AzTypeSpec fund = AzSchema.byCode('A5')!;
  final AzTypeSpec property = AzSchema.byCode('A7')!;

  setUp(() async {
    db = await openTestDb();
    uow = UnitOfWork(db);
    final AzDao dao = AzDao();
    catalog = AzController(db, dao);
    writer = AzWriteController(
      db,
      dao,
      catalog,
      uow: uow,
      lifecycle: LifecycleService(),
      uniqueness: const UniquenessService(),
    );
  });
  tearDown(() async => db.close());

  Future<int> addStock(
    String code, {
    String name = '平安银行',
    String price = '10',
    num qty = 100,
  }) =>
      writer.createEntry(
        stock,
        <String, Object?>{'name': name},
        <String, Object?>{
          'code': code,
          'cost_price': price,
          'total_quantity': qty,
        },
      );

  Future<int> addFund(
    String code, {
    String name = '沪深300ETF',
    String costNav = '1.5',
    num qty = 1000,
  }) =>
      writer.createEntry(
        fund,
        <String, Object?>{'name': name},
        <String, Object?>{
          'code': code,
          'current_nav': costNav,
          'cost_nav': costNav,
          'quantity': qty,
        },
      );

  Future<int> addProperty(String name, {String value = '2500000'}) =>
      writer.createEntry(
        property,
        <String, Object?>{'name': name},
        <String, Object?>{
          'purchase_amount': '2000000',
          'current_value': value,
        },
      );

  group('股票 / 基金：按编码判重', () {
    test('不同编码可以各建一条', () async {
      expect(await addStock('000001'), greaterThan(0));
      expect(await addStock('600000', name: '浦发银行'), greaterThan(0));
      expect((await db.query('az_asset_stock')).length, 2);
    });

    test('同编码再加一条被拒，并提示去该资产下「再次买入」', () async {
      await addStock('000001');
      await expectThrows<StateError>(
        () => addStock('000001', name: '另一只股票'),
      );
      expect((await db.query('az_asset_stock')).length, 1);
      expect((await db.query('az_assets')).length, 1);
    });

    test('编码两端空格按 trim 后判重', () async {
      await addStock('600519');
      await expectThrows<StateError>(() => addStock(' 600519 '));
    });

    test('基金同样按编码判重', () async {
      await addFund('110020');
      await expectThrows<StateError>(
        () => addFund('110020', name: '同名基金'),
      );
      await addFund('161725', name: '另一只基金');
      expect((await db.query('az_asset_fund')).length, 2);
    });

    test('股票与基金各自成域：同一串数字互不冲突', () async {
      expect(await addStock('000001'), greaterThan(0));
      expect(await addFund('000001'), greaterThan(0));
    });

    test('股票 / 基金不填编码 → 拒绝新增', () async {
      await expectThrows<ArgumentError>(
        () => writer.createEntry(
          stock,
          <String, Object?>{'name': '没代码的股票'},
          <String, Object?>{
            'code': '   ',
            'cost_price': '10',
            'total_quantity': 100,
          },
        ),
      );
    });

    test('软删后编码不占位，可以重新新增', () async {
      final int id = await addStock('000001');
      await writer.removeEntry(stock, id, '不想要了');
      expect(await addStock('000001', name: '重新建档'), greaterThan(0));
    });

    test('编辑把编码改成别的资产已用的编码 → 拒绝', () async {
      await addStock('000001');
      final int second = await addStock('600000', name: '浦发银行');
      await expectThrows<StateError>(
        () => writer.updateEntry(
          stock,
          second,
          <String, Object?>{'name': '浦发银行'},
          <String, Object?>{'code': '000001'},
        ),
      );
      final List<Map<String, Object?>> rows = await db.query(
        'az_asset_stock',
        where: 'asset_id = ?',
        whereArgs: <Object?>[second],
      );
      expect(rows.first['code'], '600000', reason: '失败的编辑不得落库');
    });

    test('编辑保留自身编码不算重复', () async {
      final int id = await addStock('000001');
      await writer.updateEntry(
        stock,
        id,
        <String, Object?>{'name': '平安银行（改名）'},
        <String, Object?>{'code': '000001'},
      );
      final List<Map<String, Object?>> mains = await db.query('az_assets');
      expect(mains.first['name'], '平安银行（改名）');
    });
  });

  group('其他资产：不按名称查重', () {
    test('同名房产可以登记两条（库层也没有名称唯一索引）', () async {
      expect(await addProperty('自住房'), greaterThan(0));
      expect(await addProperty('自住房', value: '1800000'), greaterThan(0));
      expect((await db.query('az_assets')).length, 2);
    });

    test('股票与房产同名互不影响', () async {
      expect(await addStock('000001', name: '投资房'), greaterThan(0));
      expect(await addProperty('投资房'), greaterThan(0));
    });
  });
}
