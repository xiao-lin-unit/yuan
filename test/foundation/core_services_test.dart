import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/category/category_db.dart';
import 'package:yuan/database/ledger/az_db.dart';
import 'package:yuan/service/core/entity_registry.dart';
import 'package:yuan/service/core/service_registry.dart';
import 'package:yuan/service/core/startup_contract_check.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/core/uniqueness_service.dart';

import '../support/account_fixtures.dart';
import '../support/db_harness.dart';

/// 地基：名称 / 代码查重（写侧唯一真源）与启动期契约校验。
void main() {
  group('UniquenessService：名称查重口径', () {
    late Database db;
    const UniquenessService unique = UniquenessService();

    setUp(() async => db = await openTestDb());
    tearDown(() async => db.close());

    test('账户同名占用；排除自身后不再占用', () async {
      final int id = await insertAccountRow(db, name: '工资卡');
      expect(
        await unique.nameExists(db, EntityKind.account, '工资卡'),
        isTrue,
      );
      expect(
        await unique.nameExists(db, EntityKind.account, '工资卡', excludeId: id),
        isFalse,
      );
      expect(
        await unique.nameExists(db, EntityKind.account, '别的卡'),
        isFalse,
      );
    });

    test('名称两端空格自动 trim', () async {
      await insertAccountRow(db, name: '现金');
      expect(await unique.nameExists(db, EntityKind.account, '  现金  '), isTrue);
    });

    test('软删账户不占位（回收站里可以重建同名）', () async {
      final int id = await insertAccountRow(db, name: '旧卡');
      await db.update(
        AccountDb.accountsTable,
        <String, Object?>{'deleted_at': 1, 'delete_reason': '销户'},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      expect(await unique.nameExists(db, EntityKind.account, '旧卡'), isFalse);
    });

    test('不同账本互不影响', () async {
      await insertAccountRow(db, name: '工资卡');
      expect(
        await unique.nameExists(
          db,
          EntityKind.account,
          '工资卡',
          bookId: '另一个账本',
        ),
        isFalse,
      );
    });

    test('分类查重按支出 / 收入隔离', () async {
      // 种子数据里「其他」在支出与收入各有一条。
      expect(
        await unique.nameExists(
          db,
          EntityKind.category,
          '其他',
          categoryKind: 'expense',
        ),
        isTrue,
      );
      expect(
        await unique.nameExists(
          db,
          EntityKind.category,
          '其他',
          categoryKind: 'income',
        ),
        isTrue,
      );

      final int now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(CategoryDb.tableName, <String, Object?>{
        'book_id': 'default',
        'kind': 'expense',
        'name': '只属于支出的名字',
        'icon_kind': 'icon',
        'icon_value': 'other',
        'created_at': now,
        'updated_at': now,
      });
      expect(
        await unique.nameExists(
          db,
          EntityKind.category,
          '只属于支出的名字',
          categoryKind: 'expense',
        ),
        isTrue,
      );
      expect(
        await unique.nameExists(
          db,
          EntityKind.category,
          '只属于支出的名字',
          categoryKind: 'income',
        ),
        isFalse,
      );
    });

    test('资产不参与名称查重（只有股票 / 基金按编码查重）', () async {
      final int now = DateTime.now().millisecondsSinceEpoch;
      Future<void> insertAsset(String name) => db.insert(AzDb.az_assets, <String, Object?>{
            'book_id': 'default',
            'asset_class': 'A7',
            'name': name,
            'created_at': now,
            'updated_at': now,
          });

      // 同名房产是合法数据：库层不再有名称唯一索引。
      await insertAsset('自住房');
      await insertAsset('自住房');
      expect((await db.query(AzDb.az_assets)).length, 2);

      // 查重接口也不再支持资产名称查重，避免别的入口又拦一次。
      expect(EntityKind.asset.supportsUniqueName, isFalse);
      await expectThrows<ArgumentError>(
        () => unique.nameExists(db, EntityKind.asset, '自住房'),
      );
    });

    test('资债两侧都不参与名称查重，写入口也没有负债 assertUnique', () async {
      expect(EntityKind.asset.supportsUniqueName, isFalse);
      expect(EntityKind.liability.supportsUniqueName, isFalse);
      await expectThrows<ArgumentError>(
        () => unique.nameExists(db, EntityKind.liability, '房贷'),
      );
      await expectThrows<ArgumentError>(
        () => unique.assertUnique(db, EntityKind.liability, name: '房贷'),
      );
      final String writer = File('lib/service/ledger/az_controller.dart')
          .readAsStringSync();
      expect(writer.contains('assertUnique'), isFalse,
          reason: '资债写入口不再做名称查重');
      final String registry =
          File('lib/service/core/entity_registry.dart').readAsStringSync();
      expect(registry.contains('supportsUniqueName: true, supportsReorder: true'),
          isFalse);
    });

    test('assertUnique：重名抛人话异常，不支持的实体抛 ArgumentError', () async {
      await insertAccountRow(db, name: '工资卡');
      await expectThrows<ArgumentError>(
        () => unique.assertUnique(db, EntityKind.account, name: '工资卡'),
      );
      // 用户实体不支持名称查重 → ArgumentError
      await expectThrows<ArgumentError>(
        () => unique.nameExists(db, EntityKind.user, 'x'),
      );
    });

    test('空名称在库层面视为重复或非重复都不得抛 SQL 异常', () async {
      // 只验证 SQL 可执行（空名由表单 required 拦截，不在查重层做业务判断）。
      expect(
        await unique.nameExists(db, EntityKind.account, ''),
        isFalse,
      );
    });
  });

  group('启动期契约校验', () {
    late UnitOfWork uow;

    setUp(() async {
      final Database db = await openTestDb();
      uow = UnitOfWork(db);
    });

    test('providerTypeOf 从 Provider 实现类名里取泛型实参', () {
      expect(
        providerTypeOf(Provider<UnitOfWork>.value(value: uow)).toString(),
        'UnitOfWork',
      );
      final ChangeNotifier notifier = _FakeNotifier();
      expect(
        providerTypeOf(ChangeNotifierProvider<ChangeNotifier>.value(value: notifier))
            .toString(),
        'ChangeNotifier',
      );
    });

    test('实例与 Provider 一致时静默通过', () {
      final List<SingleChildWidget> providers = <SingleChildWidget>[
        Provider<UnitOfWork>.value(value: uow),
      ];
      checkStartupContracts(
        uow,
        <ServiceInstance>[ServiceInstance(UnitOfWork, uow, uow: uow)],
        providers,
      );
    });

    test('漏注册 Provider 直接抛，文案指出缺注册', () {
      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[ServiceInstance(UnitOfWork, uow, uow: uow)],
          <SingleChildWidget>[],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.message.toString(),
            'message',
            contains('缺注册'),
          ),
        ),
      );
    });

    test('重复注册同一类型直接抛', () {
      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[ServiceInstance(UnitOfWork, uow, uow: uow)],
          <SingleChildWidget>[
            Provider<UnitOfWork>.value(value: uow),
            Provider<UnitOfWork>.value(value: uow),
          ],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.message.toString(),
            'message',
            contains('重复注册'),
          ),
        ),
      );
    });

    test('业务处理器持有另一个 UnitOfWork 实例直接抛', () {
      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[
            ServiceInstance(
              UnitOfWork,
              uow,
              name: '自建 Controller',
              uow: UnitOfWork(_FakeDb()),
            ),
          ],
          <SingleChildWidget>[Provider<UnitOfWork>.value(value: uow)],
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('装配清单自检：空清单 / 重复类型 / 实例漏登记', () {
      final ServiceEntry<Object> entry = ServiceEntry<Object>(
        UnitOfWork,
        (ServiceLocator l) => l.uow,
      );

      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[ServiceInstance(UnitOfWork, uow)],
          <SingleChildWidget>[Provider<UnitOfWork>.value(value: uow)],
          registry: <ServiceEntry<Object>>[],
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[ServiceInstance(UnitOfWork, uow)],
          <SingleChildWidget>[Provider<UnitOfWork>.value(value: uow)],
          registry: <ServiceEntry<Object>>[entry, entry],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.message.toString(),
            'message',
            contains('重复类型'),
          ),
        ),
      );

      expect(
        () => checkStartupContracts(
          uow,
          <ServiceInstance>[
            ServiceInstance(UnitOfWork, uow),
            ServiceInstance(UniquenessService, const UniquenessService()),
          ],
          <SingleChildWidget>[
            Provider<UnitOfWork>.value(value: uow),
            Provider<UniquenessService>.value(value: const UniquenessService()),
          ],
          registry: <ServiceEntry<Object>>[entry],
        ),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.message.toString(),
            'message',
            contains('未在 registry 登记'),
          ),
        ),
      );
    });
  });
}

class _FakeNotifier extends ChangeNotifier {}

/// 只为构造一个「不同实例」的 UnitOfWork（不参与真实读写）。
class _FakeDb implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
