import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/account/account_record.dart';

import '../support/db_harness.dart';

/// 地基：流水写入 + 账户累计值（准确性问题 10.9 / 附录 E 单写点原则）。
/// 每条断言都对应一条「账不能算错」的铁律。
void main() {
  late Database db;
  final DateTime now = DateTime(2026, 12, 16, 10);
  final AccountEntryDao entryDao = AccountEntryDao();

  setUp(() async => db = await openTestDb());
  tearDown(() async => db.close());

  Future<int> insertAccount({
    AccountKind kind = AccountKind.liquid,
    AccountType type = AccountType.bank,
    String name = '工资卡',
    double initialBalance = 0,
    double? creditLimit,
  }) async {
    final bool isCredit = kind == AccountKind.credit;
    final int id = await db.insert(AccountDb.accountsTable, <String, Object?>{
      'kind': kind.dbValue,
      'type': type.dbValue,
      'name': name,
      'balance': '0',
      'initial_balance': '0',
      'is_liquid': kind == AccountKind.liquid ? 1 : 0,
      'include_in_net_worth': isCredit ? 0 : 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    if (isCredit) {
      await db.insert(AccountDb.creditTable, <String, Object?>{
        'account_id': id,
        'credit_limit': creditLimit == null ? '20000' : creditLimit.toString(),
        'min_payment_rate': 0.1,
        'current_period_spent': '0',
        'period_installed_amount': '0',
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
    }
    return id;
  }

  AccountEntryRecord entry({
    required int accountId,
    required AccountDirection direction,
    required double amount,
    AccountEntryType entryType = AccountEntryType.expense,
    String reason = '',
    String? transferGroupId,
    int? counterpartyAccountId,
    DateTime? occurredAt,
  }) =>
      AccountEntryRecord(
        accountId: accountId,
        direction: direction,
        amount: amount,
        balanceAfter: 0,
        entryType: entryType,
        occurredAt: occurredAt ?? now,
        reason: reason,
        transferGroupId: transferGroupId,
        counterpartyAccountId: counterpartyAccountId,
        createdAt: now,
      );

  Future<double> balanceOf(int id) async {
    final List<Map<String, Object?>> rows = await db.query(
      AccountDb.accountsTable,
      columns: <String>['balance'],
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return double.parse(rows.first['balance'] as String);
  }

  group('储蓄类：余额 = 期初 + Σ入账 − Σ出账', () {
    test('开户入账 → 出账 → 余额与逐笔快照都精确', () async {
      final int id = await insertAccount();

      final double b1 = await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.inbound,
          amount: 1000,
          entryType: AccountEntryType.opening,
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(b1, 1000);
      expect(await balanceOf(id), 1000);

      final double b2 = await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 300.25,
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(b2, 699.75);
      expect(await balanceOf(id), 699.75);

      // 逐笔快照：balance_after 与余额恒等式可回放
      final List<AccountEntryRecord> list =
          await entryDao.listForAccount(db, id);
      expect(list.length, 2);
      expect(list.first.balanceAfter, 699.75);
      expect(list.last.balanceAfter, 1000);
      expect(list.first.creditLimitAfter, isNull);
      expect(list.first.bookId, 'default');
    });

    test('0.1 + 0.2 必须等于 0.3（整数分累加，不吃浮点误差）', () async {
      final int id = await insertAccount();
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.inbound, amount: 0.1),
        rule: AccountBalanceRule.savings,
      );
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.inbound, amount: 0.2),
        rule: AccountBalanceRule.savings,
      );
      expect(await balanceOf(id), 0.3);
      expect(
        (await db.query(AccountDb.accountsTable, columns: <String>['balance'], where: 'id = ?', whereArgs: <Object?>[id])).first['balance'],
        '0.30',
        reason: '余额列落库固定两位小数',
      );
    });

    test('可以透支为负（4.7：余额不足仍可记账）', () async {
      final int id = await insertAccount();
      final double after = await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.outbound, amount: 50),
        rule: AccountBalanceRule.savings,
      );
      expect(after, -50);
    });

    test('恒等式审计：账实相符返回 0', () async {
      final int id = await insertAccount();
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.inbound, amount: 800),
        rule: AccountBalanceRule.savings,
      );
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.outbound, amount: 120.5),
        rule: AccountBalanceRule.savings,
      );
      expect(await entryDao.auditBalance(db, id), 0);
    });
  });

  group('信用卡：已用额度 = Σ出账 − Σ入账', () {
    test('消费出账加、还款入账减，并维护本期消费额', () async {
      final int id = await insertAccount(
        kind: AccountKind.credit,
        type: AccountType.creditCard,
        name: '招行信用卡',
      );

      final double b1 = await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 1200,
          entryType: AccountEntryType.creditSpend,
        ),
        rule: AccountBalanceRule.credit,
      );
      expect(b1, 1200);

      final double b2 = await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 800,
          entryType: AccountEntryType.creditSpend,
        ),
        rule: AccountBalanceRule.credit,
      );
      expect(b2, 2000);

      final List<Map<String, Object?>> creditRows = await db.query(
        AccountDb.creditTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );
      expect(creditRows.first['current_period_spent'], '2000');

      final double b3 = await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.inbound,
          amount: 500,
          entryType: AccountEntryType.creditRepay,
          transferGroupId: 'repay_1',
          counterpartyAccountId: id,
        ),
        rule: AccountBalanceRule.credit,
      );
      expect(b3, 1500);

      // 还款不改本期消费额
      expect(
        (await db.query(AccountDb.creditTable, where: 'account_id = ?', whereArgs: <Object?>[id])).first['current_period_spent'],
        '2000',
      );

      // 逐笔快照带总额度
      final List<AccountEntryRecord> list =
          await entryDao.listForAccount(db, id);
      expect(list.first.creditLimitAfter, 20000);
      expect(await entryDao.auditBalance(db, id), 0);
    });

    test('信用卡不因 0.1 + 0.2 漂移', () async {
      final int id = await insertAccount(kind: AccountKind.credit);
      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 0.1,
          entryType: AccountEntryType.creditSpend,
        ),
        rule: AccountBalanceRule.credit,
      );
      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 0.2,
          entryType: AccountEntryType.creditSpend,
        ),
        rule: AccountBalanceRule.credit,
      );
      expect(await balanceOf(id), 0.3);
    });
  });

  group('K4 净转入额：只在转入 / 转出 / 调整时联动', () {
    Future<int> insertInvest() async {
      final int id = await db.insert(AccountDb.accountsTable, <String, Object?>{
        'kind': 'investment',
        'type': 'stock_account',
        'name': '华泰证券',
        'balance': '0',
        'initial_balance': '0',
        'is_liquid': 0,
        'include_in_net_worth': 1,
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
      await db.insert(AccountDb.investmentTable, <String, Object?>{
        'account_id': id,
        'net_transfer_in': '1000',
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });
      return id;
    }

    Future<String> netTransfer(int id) async {
      final List<Map<String, Object?>> rows = await db.query(
        AccountDb.investmentTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );
      return rows.first['net_transfer_in'] as String;
    }

    test('转入加、转出减、调整跟随，买入不改', () async {
      final int id = await insertInvest();

      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.inbound,
          amount: 500,
          entryType: AccountEntryType.transferIn,
          transferGroupId: 'tx_1',
          counterpartyAccountId: id,
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(await netTransfer(id), '1500');

      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 200,
          entryType: AccountEntryType.transferOut,
          transferGroupId: 'tx_2',
          counterpartyAccountId: id,
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(await netTransfer(id), '1300');

      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.outbound,
          amount: 100,
          entryType: AccountEntryType.assetBuy,
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(await netTransfer(id), '1300', reason: '买入不改净转入额');

      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.inbound,
          amount: 50,
          entryType: AccountEntryType.adjustment,
          reason: '对账',
        ),
        rule: AccountBalanceRule.savings,
      );
      expect(await netTransfer(id), '1350');
    });
  });

  group('流水查询：分页 / 过滤 / 汇总', () {
    test('按时间倒序、方向过滤、真分页', () async {
      final int id = await insertAccount();
      for (int i = 0; i < 5; i++) {
        await entryDao.append(
          db,
          entry(
            accountId: id,
            direction: i.isEven
                ? AccountDirection.inbound
                : AccountDirection.outbound,
            amount: 100 + i.toDouble(),
            entryType: i.isEven
                ? AccountEntryType.income
                : AccountEntryType.expense,
            occurredAt: now.add(Duration(days: i)),
          ),
          rule: AccountBalanceRule.savings,
        );
      }

      final List<AccountEntryRecord> page1 =
          await entryDao.listForAccount(db, id, limit: 2);
      expect(page1.length, 2);
      expect(page1.first.occurredAt, now.add(const Duration(days: 4)));

      final List<AccountEntryRecord> page2 =
          await entryDao.listForAccount(db, id, limit: 2, offset: 2);
      expect(page2.first.occurredAt, now.add(const Duration(days: 2)));

      final List<AccountEntryRecord> onlyOut = await entryDao.listForAccount(
        db,
        id,
        direction: AccountDirection.outbound,
      );
      expect(onlyOut.length, 2);
      expect(
        onlyOut.every((AccountEntryRecord e) => e.direction == AccountDirection.outbound),
        isTrue,
      );

      expect(await entryDao.countForAccount(db, id), 5);
      expect(
        await entryDao.countForAccount(
          db,
          id,
          direction: AccountDirection.inbound,
        ),
        3,
      );
      expect(
        await entryDao.countForAccount(
          db,
          id,
          from: now.add(const Duration(days: 3)),
        ),
        2,
      );
    });

    test('summaryFor 给出总入账 / 总出账 / 当前余额', () async {
      final int id = await insertAccount();
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.inbound, amount: 1000, entryType: AccountEntryType.income),
        rule: AccountBalanceRule.savings,
      );
      await entryDao.append(
        db,
        entry(accountId: id, direction: AccountDirection.outbound, amount: 250, entryType: AccountEntryType.expense),
        rule: AccountBalanceRule.savings,
      );

      final AccountEntrySummary s = await entryDao.summaryFor(db, id);
      expect(s.inbound, 1000);
      expect(s.outbound, 250);
      expect(s.balanceAfter, 750);
    });

    test('balanceBefore 取指定时点前的累计值，repaidSince 只算信用卡还款入账', () async {
      final int card = await insertAccount(
        kind: AccountKind.credit,
        name: '中信信用卡',
      );
      await entryDao.append(
        db,
        entry(
          accountId: card,
          direction: AccountDirection.outbound,
          amount: 2000,
          entryType: AccountEntryType.creditSpend,
          occurredAt: now.subtract(const Duration(days: 10)),
        ),
        rule: AccountBalanceRule.credit,
      );
      await entryDao.append(
        db,
        entry(
          accountId: card,
          direction: AccountDirection.inbound,
          amount: 600,
          entryType: AccountEntryType.creditRepay,
          occurredAt: now.subtract(const Duration(days: 2)),
          transferGroupId: 'repay_x',
          counterpartyAccountId: card,
        ),
        rule: AccountBalanceRule.credit,
      );

      expect(
        await entryDao.balanceBefore(db, card, now.subtract(const Duration(days: 5))),
        2000,
      );
      expect(
        await entryDao.repaidSince(db, card, now.subtract(const Duration(days: 5))),
        600,
      );
    });

    test('usageByAccount 按使用频次 / 最近使用排序', () async {
      final int a = await insertAccount(name: 'A卡');
      final int b = await insertAccount(name: 'B卡');
      await entryDao.append(
        db,
        entry(accountId: a, direction: AccountDirection.inbound, amount: 10, entryType: AccountEntryType.income, occurredAt: now.subtract(const Duration(days: 3))),
        rule: AccountBalanceRule.savings,
      );
      await entryDao.append(
        db,
        entry(accountId: b, direction: AccountDirection.inbound, amount: 10, entryType: AccountEntryType.income),
        rule: AccountBalanceRule.savings,
      );

      final List<AccountUsage> usage = await entryDao.usageByAccount(db);
      expect(usage.first.accountId, b);
      expect(usage.length, 2);
    });

    test('expenseStats：非信用卡账户的出账，还款金额单独归到资产抵消', () async {
      final int bank = await insertAccount(name: '工资卡');
      final int card = await insertAccount(kind: AccountKind.credit, name: '信用卡');

      await entryDao.append(
        db,
        entry(accountId: bank, direction: AccountDirection.outbound, amount: 300, entryType: AccountEntryType.expense),
        rule: AccountBalanceRule.savings,
      );
      await entryDao.append(
        db,
        entry(
          accountId: bank,
          direction: AccountDirection.outbound,
          amount: 1000,
          entryType: AccountEntryType.creditRepay,
          transferGroupId: 'repay_1',
          counterpartyAccountId: card,
        ),
        rule: AccountBalanceRule.savings,
      );
      // 信用卡侧消费不进视图
      await entryDao.append(
        db,
        entry(accountId: card, direction: AccountDirection.outbound, amount: 999, entryType: AccountEntryType.creditSpend),
        rule: AccountBalanceRule.credit,
      );

      final AccountExpenseStats stats = await entryDao.expenseStats(db);
      expect(stats.livingCost, 300);
      expect(stats.assetOffset, 1000);
      expect(stats.actualExpense, 1300);
    });
  });

  group('边界与失败回滚', () {
    test('账户不存在 / 已软删 → StateError', () async {
      await expectThrows<StateError>(
        () => entryDao.append(
          db,
          entry(accountId: 9999, direction: AccountDirection.inbound, amount: 1),
          rule: AccountBalanceRule.savings,
        ),
      );

      final int id = await insertAccount();
      await db.update(
        AccountDb.accountsTable,
        <String, Object?>{'deleted_at': 1, 'delete_reason': '销户'},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      await expectThrows<StateError>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: 1),
          rule: AccountBalanceRule.savings,
        ),
      );
    });

    test('金额为 0 / 负数被 CHECK 挡住，余额不变', () async {
      final int id = await insertAccount();
      await expectThrows<DatabaseException>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: 0),
          rule: AccountBalanceRule.savings,
        ),
      );
      await expectThrows<DatabaseException>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: -10),
          rule: AccountBalanceRule.savings,
        ),
      );
      expect(await balanceOf(id), 0);
      expect(await entryDao.countForAccount(db, id), 0);
    });

    test('余额越过单笔上限 → 拒绝落库（防止单位传错）', () async {
      final int id = await insertAccount();
      await entryDao.append(
        db,
        entry(
          accountId: id,
          direction: AccountDirection.inbound,
          amount: 1000000000,
          entryType: AccountEntryType.income,
        ),
        rule: AccountBalanceRule.savings,
      );
      // debug 下 assert 先抛，release 下抛 ArgumentError；都表示已拒绝落库。
      await expectThrows<Error>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: 1, entryType: AccountEntryType.income),
          rule: AccountBalanceRule.savings,
        ),
      );
      expect(await balanceOf(id), 1000000000);
    });

    test('NaN / 无穷金额被入口守卫拦下', () async {
      final int id = await insertAccount();
      await expectThrows<Error>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: double.nan),
          rule: AccountBalanceRule.savings,
        ),
      );
      await expectThrows<Error>(
        () => entryDao.append(
          db,
          entry(accountId: id, direction: AccountDirection.inbound, amount: double.infinity),
          rule: AccountBalanceRule.savings,
        ),
      );
    });

    test('调整流水缺原因被 CHECK 挡住', () async {
      final int id = await insertAccount();
      await expectThrows<DatabaseException>(
        () => entryDao.append(
          db,
          entry(
            accountId: id,
            direction: AccountDirection.inbound,
            amount: 10,
            entryType: AccountEntryType.adjustment,
          ),
          rule: AccountBalanceRule.savings,
        ),
      );
    });
  });
}
