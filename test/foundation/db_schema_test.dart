import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/category/category_db.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/database/user/user_db.dart';

import '../support/db_harness.dart';

/// 地基：全库 Schema 装配（DatabaseService._onCreate 的同一份模块清单）。
/// 建表 / 索引 / CHECK / 种子任何一处漂移，下游所有功能都会跟着错。
void main() {
  late Database db;

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  test('四张模块表 + 资债 32 张表全部建齐', () async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
    );
    final Set<String> tables =
        rows.map((Map<String, Object?> r) => r['name'] as String).toSet();

    const List<String> required = <String>[
      'user_info',
      'categories',
      'accounts',
      'account_credit',
      'account_investment',
      'account_category_bindings',
      'account_entries',
      'flow_records',
    ];
    for (final String t in <String>[...required, ...AzSchema.allTables]) {
      expect(tables.contains(t), isTrue, reason: '缺少表 $t');
    }
  });

  test('关键索引建齐（名称唯一 / 流水按账户时间 / 分类列表）', () async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
    );
    final Set<String> indexes =
        rows.map((Map<String, Object?> r) => r['name'] as String).toSet();
    for (final String name in <String>[
      'uq_accounts_active_name',
      'uq_categories_active_name',
      'idx_entries_account_time',
      'idx_entries_transfer',
      'idx_bindings_category',
      'idx_flow_records_list',
      'idx_flow_records_reimburse',
    ]) {
      expect(indexes.contains(name), isTrue, reason: '缺少索引 $name');
    }
    // 资产不建名称唯一索引：只有股票 / 基金按编码查重。
    expect(
      indexes.contains('uq_az_assets_active_name'),
      isFalse,
      reason: '资产名称不应唯一（房产 / 车辆等同名是合法数据）',
    );
  });

  test('种子数据：默认用户 1 条，分类 41 条（支出 31 + 收入 10）', () async {
    final List<Map<String, Object?>> user =
        await db.query(UserDb.tableName);
    expect(user.length, 1);
    expect(user.first['id'], 1);
    expect(user.first['username'], '未设置名称');

    final List<Map<String, Object?>> categories =
        await db.query(CategoryDb.tableName);
    expect(categories.length, CategoryDb.seeds.length);
    expect(categories.length, 41);
    expect(
      categories.where((Map<String, Object?> c) => c['kind'] == 'expense').length,
      31,
    );
    expect(
      categories.where((Map<String, Object?> c) => c['kind'] == 'income').length,
      10,
    );
    expect(
      categories.every((Map<String, Object?> c) => c['preset'] == 1),
      isTrue,
    );
  });

  test('用户表 / 分类表可重复执行建表脚本（幂等，不重复灌种子）', () async {
    await db.transaction((Transaction txn) async {
      await UserDb().onCreate(txn);
      await CategoryDb().onCreate(txn);
    });
    expect((await db.query(UserDb.tableName)).length, 1);
    expect((await db.query(CategoryDb.tableName)).length, 41);
  });

  group('accounts 跨列 CHECK：四类账户的口径铁律', () {
    Future<void> insertRaw({
      required String kind,
      required String type,
      String name = 'x',
      int isLiquid = 0,
      int includeInNetWorth = 1,
      String initialBalance = '0',
    }) async {
      final int now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(AccountDb.accountsTable, <String, Object?>{
        'kind': kind,
        'type': type,
        'name': name,
        'balance': '0',
        'initial_balance': initialBalance,
        'is_liquid': isLiquid,
        'include_in_net_worth': includeInNetWorth,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('信用卡不得计入可用余额 / 净资产', () async {
      await expectThrows<DatabaseException>(
        () => insertRaw(
          kind: 'credit',
          type: 'credit_card',
          isLiquid: 0,
          includeInNetWorth: 1,
        ),
      );
      await insertRaw(
        kind: 'credit',
        type: 'credit_card',
        isLiquid: 0,
        includeInNetWorth: 0,
      );
    });

    test('其他资金账户 / 投资账户的 is_liquid 恒为 0', () async {
      await expectThrows<DatabaseException>(
        () => insertRaw(kind: 'restricted', type: 'gift_card', isLiquid: 1),
      );
      await expectThrows<DatabaseException>(
        () => insertRaw(kind: 'investment', type: 'stock_account', isLiquid: 1),
      );
    });

    test('社保 / 公积金不得计入流动资金', () async {
      await expectThrows<DatabaseException>(
        () => insertRaw(kind: 'restricted', type: 'housing_fund', isLiquid: 1),
      );
    });

    test('流动资金账户的 is_liquid 恒为 1', () async {
      await expectThrows<DatabaseException>(
        () => insertRaw(kind: 'liquid', type: 'bank', isLiquid: 0),
      );
      await insertRaw(kind: 'liquid', type: 'bank', isLiquid: 1);
    });

    test('期初余额不允许为负', () async {
      await expectThrows<DatabaseException>(
        () => insertRaw(
          kind: 'liquid',
          type: 'bank',
          isLiquid: 1,
          initialBalance: '-1',
        ),
      );
    });
  });

  group('account_entries CHECK：金额与三组跨列一致性', () {
    late int accountId;

    setUp(() async {
      accountId = await db.insert(AccountDb.accountsTable, <String, Object?>{
        'kind': 'liquid',
        'type': 'bank',
        'name': '工资卡',
        'balance': '0',
        'initial_balance': '0',
        'is_liquid': 1,
        'include_in_net_worth': 1,
        'created_at': 1,
        'updated_at': 1,
      });
    });

    Future<void> insertEntry(Map<String, Object?> override) async {
      final int now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(AccountDb.entriesTable, <String, Object?>{
        'account_id': accountId,
        'direction': 'in',
        'amount': '100',
        'balance_after': '100',
        'entry_type': 'income',
        'occurred_at': now,
        'created_at': now,
        'updated_at': now,
        ...override,
      });
    }

    test('金额必须大于 0（方向表达增减，不用负数）', () async {
      await expectThrows<DatabaseException>(
        () => insertEntry(<String, Object?>{'amount': '0'}),
      );
      await expectThrows<DatabaseException>(
        () => insertEntry(<String, Object?>{'amount': '-100'}),
      );
      await insertEntry(<String, Object?>{});
    });

    test('余额调整必须填原因', () async {
      await expectThrows<DatabaseException>(
        () => insertEntry(<String, Object?>{'entry_type': 'adjustment'}),
      );
      await insertEntry(<String, Object?>{
        'entry_type': 'adjustment',
        'reason': '对账',
      });
    });

    test('转账 / 还款必须成对（组号 + 对手账户）', () async {
      await expectThrows<DatabaseException>(
        () => insertEntry(<String, Object?>{'entry_type': 'transfer_out'}),
      );
      await insertEntry(<String, Object?>{
        'entry_type': 'transfer_out',
        'direction': 'out',
        'transfer_group_id': 'g1',
        'counterparty_account_id': accountId,
      });
    });

    test('开户流水只能是入账', () async {
      await expectThrows<DatabaseException>(
        () => insertEntry(<String, Object?>{
          'entry_type': 'opening',
          'direction': 'out',
        }),
      );
      await insertEntry(<String, Object?>{'entry_type': 'opening'});
    });
  });

  test('账户名称唯一索引只约束「未软删」的行', () async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    Future<int> insert(String name) => db.insert(
          AccountDb.accountsTable,
          <String, Object?>{
            'kind': 'liquid',
            'type': 'bank',
            'name': name,
            'balance': '0',
            'initial_balance': '0',
            'is_liquid': 1,
            'include_in_net_worth': 1,
            'created_at': now,
            'updated_at': now,
          },
        );

    await insert('现金');
    await expectThrows<DatabaseException>(() => insert('现金'));

    await db.update(
      AccountDb.accountsTable,
      <String, Object?>{'deleted_at': now, 'delete_reason': '测试'},
      where: 'name = ?',
      whereArgs: <Object?>['现金'],
    );
    // 软删后名字可以复用（回收站不占位）。
    await insert('现金');
  });
}
