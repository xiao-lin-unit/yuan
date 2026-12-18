import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_db.dart';

import '../support/db_harness.dart';

/// 地基：v7→v8 与 v9→v10 迁移 —— 资产 / 负债名称唯一索引撤销。
///
/// `_onUpgrade` 是 DatabaseService 的私有方法，且 `_open` 依赖
/// path_provider 落磁盘，测试里无法直接驱动真升级。这里用同一份
/// [openTestDb]（与 _onCreate 相同的模块清单与顺序）造出 v8 全新库，
/// 再手工补回 v7 / v9 的那条唯一索引来复现旧库，实跑迁移 SQL 验证效果；
/// 另加一条静态断言，确保迁移块本身没被删掉，且全新安装不建回索引。
void main() {
  late Database db;

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  Future<void> insertAsset(String name) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await db.insert(AzDb.az_assets, <String, Object?>{
      'asset_class': 'A7',
      'name': name,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<Set<String>> indexes() async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
    );
    return rows.map((Map<String, Object?> r) => r['name'] as String).toSet();
  }

  test('v7→v8：撤销名称唯一索引后，同名房产可写且其他索引不受影响', () async {
    // 复现 v7 旧库：全新安装已不建这条索引，这里手工补回去。
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS uq_az_assets_active_name '
        'ON ${AzDb.az_assets} (book_id, name) WHERE deleted_at IS NULL');
    expect((await indexes()).contains('uq_az_assets_active_name'), isTrue);

    await insertAsset('自住房');
    // 迁移前：库层会挡住第二条同名。
    await expectThrows<DatabaseException>(() => insertAsset('自住房'));

    // 与 DatabaseService._onUpgrade 的 oldV < 8 分支同一条语句、同一事务形态。
    await db.transaction((Transaction txn) async {
      await txn.execute('DROP INDEX IF EXISTS uq_az_assets_active_name');
    });

    final Set<String> after = await indexes();
    expect(after.contains('uq_az_assets_active_name'), isFalse,
        reason: 'v8 起资产主表不应再有名称唯一索引');
    expect(after.contains('idx_az_assets_list'), isTrue,
        reason: 'DROP 不应误伤列表索引');
    expect(after.contains('idx_az_asset_trade_record_src'), isTrue,
        reason: 'v7 的来源索引仍需保留');

    // 迁移后同名是合法事实。
    await insertAsset('自住房');
    expect((await db.query(AzDb.az_assets)).length, 2);

    // 幂等：已删掉索引的库再跑一次迁移不报错。
    await db.transaction((Transaction txn) async {
      await txn.execute('DROP INDEX IF EXISTS uq_az_assets_active_name');
    });
  });

  test('v9→v10：撤销负债名称唯一索引后，归档行不占名字、同名可写', () async {
    // 复现 v9 旧库：全新安装已不建这条索引，这里手工补回去。
    await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS uq_az_liabilities_active_name '
        'ON ${AzDb.az_liabilities} (book_id, name) WHERE deleted_at IS NULL');
    expect((await indexes()).contains('uq_az_liabilities_active_name'), isTrue);

    Future<void> insertLiability(String name, {bool archived = false}) async {
      final int now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(AzDb.az_liabilities, <String, Object?>{
        'liability_type': '贷款',
        'name': name,
        'archived': archived ? 1 : 0,
        'created_at': now,
        'updated_at': now,
      });
    }

    // 归档行同样被旧索引计入（WHERE 只滤 deleted_at），正是用户踩到的场景。
    await insertLiability('房贷', archived: true);
    await expectThrows<DatabaseException>(() => insertLiability('房贷'));

    // 与 DatabaseService._onUpgrade 的 oldV < 10 分支同一条语句、同一事务形态。
    await db.transaction((Transaction txn) async {
      await txn.execute('DROP INDEX IF EXISTS uq_az_liabilities_active_name');
    });

    final Set<String> after = await indexes();
    expect(after.contains('uq_az_liabilities_active_name'), isFalse,
        reason: 'v10 起负债主表不应再有名称唯一索引');
    expect(after.contains('idx_az_liabilities_list'), isTrue,
        reason: 'DROP 不应误伤列表索引');

    await insertLiability('房贷');
    await insertLiability('房贷');
    expect((await db.query(AzDb.az_liabilities)).length, 3,
        reason: '归档行 + 两条同名新建共存');

    // 幂等：已删掉索引的库再跑一次迁移不报错。
    await db.transaction((Transaction txn) async {
      await txn.execute('DROP INDEX IF EXISTS uq_az_liabilities_active_name');
    });
  });

  test('迁移脚本仍挂在 _onUpgrade 的 v7→v8 / v9→v10 分支', () {
    final String src =
        File('lib/database/database_shell.dart').readAsStringSync();
    expect(src.contains('static const _dbVersion = 10;'), isTrue);
    expect(src.contains('if (oldV < 10)'), isTrue);
    expect(src.contains('DROP INDEX IF EXISTS uq_az_liabilities_active_name'), isTrue);
    expect(src.contains('if (oldV < 8)'), isTrue);
    expect(src.contains('DROP INDEX IF EXISTS uq_az_assets_active_name'), isTrue);
    // 全新安装不得再偷偷建回这条索引。
    final String azDb = File('lib/database/ledger/az_db.dart').readAsStringSync();
    expect(azDb.contains('CREATE UNIQUE INDEX IF NOT EXISTS uq_az_assets_active_name'),
        isFalse);
    expect(azDb.contains('CREATE UNIQUE INDEX IF NOT EXISTS uq_az_liabilities_active_name'),
        isFalse);
    // 单语句约束：所有 db.execute 块最多一条语句。
    final RegExp block = RegExp(r"await db\.execute\('''(.*?)'''\)", dotAll: true);
    for (final RegExpMatch m in block.allMatches(azDb)) {
      expect(m.group(1)!.split(';').where((String s) => s.trim().isNotEmpty).length,
          lessThanOrEqualTo(1),
          reason: 'sqflite execute 只允许一条语句');
    }
  });
}
