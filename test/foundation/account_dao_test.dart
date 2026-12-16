import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/category/category_db.dart';

import '../support/db_harness.dart';

/// 地基：账户主表 / 次表 / 绑定表的纯 SQL 层。
/// 单写点：balance 只能由 AccountEntryDao.append 写；update 不得改余额。
void main() {
  late Database db;
  final DateTime now = DateTime(2026, 12, 16, 10);

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  AccountRecord savings({
    String name = '工资卡',
    double initialBalance = 0,
    int sortOrder = 0,
    bool archived = false,
  }) =>
      AccountRecord(
        kind: AccountKind.liquid,
        type: AccountType.bank,
        name: name,
        initialBalance: initialBalance,
        isLiquid: true,
        sortOrder: sortOrder,
        archived: archived,
        createdAt: now,
        updatedAt: now,
      );

  AccountRecord credit({String name = '招行信用卡', double limit = 20000}) =>
      AccountRecord(
        kind: AccountKind.credit,
        type: AccountType.creditCard,
        name: name,
        creditLimit: limit,
        statementDay: 5,
        dueDay: 23,
        minPaymentRate: 0.1,
        // 信用卡恒不计入「能花的钱 / 真正属于你的钱」（DDL CHECK 强制）。
        isLiquid: false,
        includeInNetWorth: false,
        createdAt: now,
        updatedAt: now,
      );

  group('插入与回读', () {
    test('储蓄账户：主表字段与金额 TEXT 往返一致', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(
        db,
        savings(initialBalance: 5000.5),
      );
      expect(id, greaterThan(0));

      final AccountRecord? loaded = await dao.byId(db, id);
      expect(loaded, isNotNull);
      expect(loaded!.kind, AccountKind.liquid);
      expect(loaded.type, AccountType.bank);
      expect(loaded.name, '工资卡');
      expect(loaded.initialBalance, 5000.5);
      expect(loaded.balance, 0);
      expect(loaded.isLiquid, isTrue);
      expect(loaded.includeInNetWorth, isTrue);
      expect(loaded.creditLimit, isNull);
      expect(loaded.netTransferIn, isNull);

      // 落库必须是十进制字符串，不是 REAL
      final List<Map<String, Object?>> raw =
          await db.query(AccountDb.accountsTable, where: 'id = ?', whereArgs: <Object?>[id]);
      expect(raw.first['initial_balance'], '5000.5');
      expect(raw.first['balance'], '0');
    });

    test('信用卡：额度 / 账单日 / 还款日写入次表，并按 LEFT JOIN 回行', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, credit());

      final List<Map<String, Object?>> sub = await db.query(
        AccountDb.creditTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );
      expect(sub.length, 1);
      expect(sub.first['credit_limit'], '20000');
      expect(sub.first['statement_day'], 5);
      expect(sub.first['due_day'], 23);
      expect(sub.first['current_period_spent'], '0');
      expect(sub.first['period_installed_amount'], '0');

      final AccountRecord loaded = (await dao.byId(db, id))!;
      expect(loaded.creditLimit, 20000);
      expect(loaded.statementDay, 5);
      expect(loaded.dueDay, 23);
      expect(loaded.availableCredit, 20000);
    });

    test('投资账户：新建时写入净转入额一行', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(
        db,
        AccountRecord(
          kind: AccountKind.investment,
          type: AccountType.stockAccount,
          name: '华泰证券',
          netTransferIn: 3000,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final AccountRecord loaded = (await dao.byId(db, id))!;
      expect(loaded.netTransferIn, 3000);
    });

    test('byId 不返回已软删账户', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, savings());
      await dao.softDelete(db, id, at: now, reason: '不用了');
      expect(await dao.byId(db, id), isNull);
    });
  });

  group('列表与排序', () {
    test('默认排除归档与软删，按 sort_order 升序', () async {
      final AccountDao dao = AccountDao();
      await dao.insert(db, savings(name: 'B卡', sortOrder: 1));
      await dao.insert(db, savings(name: 'A卡', sortOrder: 0));
      await dao.insert(db, savings(name: '归档卡', sortOrder: 2, archived: true));
      final int deletedId = await dao.insert(db, savings(name: '删掉的卡'));
      await dao.softDelete(db, deletedId, at: now, reason: '销户');

      final List<AccountRecord> list = await dao.listAll(db);
      expect(list.map((AccountRecord a) => a.name).toList(), <String>['A卡', 'B卡']);

      expect((await dao.listAll(db, includeArchived: true)).length, 3);
      expect((await dao.listAll(db, includeDeleted: true)).length, 3);
    });

    test('reorder 按传入顺序重排', () async {
      final AccountDao dao = AccountDao();
      final int a = await dao.insert(db, savings(name: 'A卡'));
      final int b = await dao.insert(db, savings(name: 'B卡'));
      await dao.reorder(db, <int>[b, a]);
      final List<AccountRecord> list = await dao.listAll(db);
      expect(list.map((AccountRecord x) => x.id).toList(), <int>[b, a]);
    });
  });

  group('单写点：update 不得改余额', () {
    test('balance / initial_balance 被忽略，其它字段正常更新', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, savings(initialBalance: 1000));
      final AccountRecord loaded = (await dao.byId(db, id))!;

      final int affected = await dao.update(
        db,
        loaded.copyWith(name: '改名后', balance: 999999, note: '备注'),
      );
      expect(affected, 1);

      final AccountRecord after = (await dao.byId(db, id))!;
      expect(after.name, '改名后');
      expect(after.note, '备注');
      expect(after.balance, 0, reason: '余额只能由流水写入');
      expect(after.initialBalance, 1000, reason: '期初余额不可编辑');
    });

    test('update 传入无 id 的记录抛 ArgumentError', () async {
      await expectThrows<ArgumentError>(
        () => AccountDao().update(db, savings()),
      );
    });

    test('信用卡编辑不会覆盖方案 A 的本期消费额', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, credit());
      await db.update(
        AccountDb.creditTable,
        <String, Object?>{'current_period_spent': '456.78'},
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );

      final AccountRecord loaded = (await dao.byId(db, id))!;
      await dao.update(db, loaded.copyWith(name: '新卡名'));

      final List<Map<String, Object?>> sub = await db.query(
        AccountDb.creditTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );
      expect(sub.first['current_period_spent'], '456.78');
      expect(sub.first['credit_limit'], '20000');
    });
  });

  group('生命周期与关联', () {
    test('软删 → 恢复 → 过期清理', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, savings());

      expect(await dao.softDelete(db, id, at: now, reason: '换卡'), 1);
      expect(await dao.softDelete(db, id, at: now, reason: '重复删'), 0);

      expect(await dao.restore(db, id, now), 1);
      expect(await dao.byId(db, id), isNotNull);

      await dao.softDelete(db, id, at: now, reason: '再删');
      expect(await dao.purgeExpired(db, now.add(const Duration(days: 29))), 0);
      expect(await dao.purgeExpired(db, now.add(const Duration(days: 31))), 1);
      expect(
        (await db.query(AccountDb.accountsTable)).where(
          (Map<String, Object?> r) => r['id'] == id,
        ),
        isEmpty,
      );
    });

    test('countEntries 统计该账户流水笔数', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(db, savings());
      expect(await dao.countEntries(db, id), 0);

      await db.insert(AccountDb.entriesTable, <String, Object?>{
        'account_id': id,
        'direction': 'in',
        'amount': '100',
        'balance_after': '100',
        'entry_type': 'opening',
        'occurred_at': 1,
        'created_at': 1,
        'updated_at': 1,
      });
      expect(await dao.countEntries(db, id), 1);
    });

    test('受限账户的绑定用途全量替换', () async {
      final AccountDao dao = AccountDao();
      final int id = await dao.insert(
        db,
        AccountRecord(
          kind: AccountKind.restricted,
          type: AccountType.giftCard,
          name: '京东E卡',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final List<Map<String, Object?>> cats = await db.query(
        CategoryDb.tableName,
        columns: <String>['id'],
        limit: 2,
      );
      final Set<int> ids = cats
          .map((Map<String, Object?> c) => c['id'] as int)
          .toSet();

      await dao.replaceBindings(db, id, ids);
      expect(
        (await dao.bindingsFor(db, id))
            .map((AccountCategoryBinding b) => b.categoryId)
            .toSet(),
        ids,
      );

      await dao.replaceBindings(db, id, <int>{ids.first});
      expect((await dao.bindingsFor(db, id)).length, 1);

      await dao.replaceBindings(db, id, <int>{});
      expect(await dao.bindingsFor(db, id), isEmpty);
    });
  });
}
