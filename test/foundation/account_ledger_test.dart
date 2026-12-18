import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/unit_of_work.dart';

import '../support/account_fixtures.dart';
import '../support/db_harness.dart';

/// 地基：账户资金变动的唯一功能门面（所有余额相关功能都组合 debit / credit）。
void main() {
  late Database db;
  late UnitOfWork uow;
  late AccountLedger ledger;

  setUp(() async {
    db = await openTestDb();
    uow = UnitOfWork(db);
    ledger = AccountLedger(AccountEntryDao());
  });
  tearDown(() async => db.close());

  group('根接口 debit / credit', () {
    test('开户期初：opening 入账，余额等于期初', () async {
      final int id = await insertAccountRow(db, name: '工资卡');
      await uow.run((DatabaseExecutor txn) async {
        await ledger.opening(txn, accountId: id, amount: 8000);
      });
      expect(await rawBalanceOf(db, id), '8000.00');
    });

    test('信用卡消费：已用额度加、本期消费额加', () async {
      final int card = await insertAccountRow(
        db,
        kind: AccountKind.credit,
        type: AccountType.creditCard,
        name: '招行信用卡',
      );
      await uow.run((DatabaseExecutor txn) async {
        await ledger.spend(txn, accountId: card, amount: 186.5, note: '超市');
      });
      expect(await rawBalanceOf(db, card), '186.50');
      expect(await rawPeriodSpentOf(db, card), '186.5');
    });

    test('rule 可省略：按账户 kind 现查推导（信用卡方向取反）', () async {
      final int card = await insertAccountRow(db, kind: AccountKind.credit);
      late double after;
      await uow.run((DatabaseExecutor txn) async {
        after = await ledger.debit(
          txn,
          accountId: card,
          amount: 100,
          entryType: AccountEntryType.creditSpend,
        );
      });
      expect(after, 100, reason: '信用卡出账是欠款增加');
    });

    test('金额必须 > 0；NaN 被守卫拦下', () async {
      final int id = await insertAccountRow(db);
      await expectThrows<ArgumentError>(
        () => uow.run((DatabaseExecutor txn) async {
          await ledger.credit(
            txn,
            accountId: id,
            amount: 0,
            entryType: AccountEntryType.income,
          );
        }),
      );
      await expectThrows<Error>(
        () => uow.run((DatabaseExecutor txn) async {
          await ledger.credit(
            txn,
            accountId: id,
            amount: double.nan,
            entryType: AccountEntryType.income,
          );
        }),
      );
      expect(await rawBalanceOf(db, id), '0');
    });

    test('账户不存在 → StateError，整笔事务回滚', () async {
      await expectThrows<StateError>(
        () => uow.run((DatabaseExecutor txn) async {
          await ledger.credit(
            txn,
            accountId: 4321,
            amount: 1,
            entryType: AccountEntryType.income,
          );
        }),
      );
      expect(
        (await db.query(AccountDb.entriesTable)).length,
        0,
      );
    });
  });

  group('组合动作', () {
    test('转账：两条配对流水、金额相等、两边余额同时变', () async {
      final int from = await insertAccountRow(db, name: '工资卡', balance: '1000');
      final int to = await insertAccountRow(db, name: '零钱', balance: '0');

      await uow.run((DatabaseExecutor txn) async {
        await ledger.transfer(txn, fromId: from, toId: to, amount: 300, note: '转零钱');
      });

      expect(await rawBalanceOf(db, from), '700.00');
      expect(await rawBalanceOf(db, to), '300.00');

      final List<AccountEntryRecord> entries = await AccountEntryDao()
          .listForAccount(db, from);
      expect(entries.length, 1);
      expect(entries.first.entryType, AccountEntryType.transferOut);
      expect(entries.first.counterpartyAccountId, to);
      expect(entries.first.transferGroupId, isNotNull);

      final List<AccountEntryRecord> inEntries = await AccountEntryDao()
          .listForAccount(db, to);
      expect(inEntries.first.transferGroupId, entries.first.transferGroupId);
      expect(inEntries.first.amount, 300);
    });

    test('转账第二腿失败时整体回滚，不留半笔', () async {
      final int from = await insertAccountRow(db, name: '工资卡', balance: '1000');

      await expectThrows<StateError>(
        () => uow.run((DatabaseExecutor txn) async {
          await ledger.transfer(txn, fromId: from, toId: 7777, amount: 300, note: 'x');
        }),
      );

      expect(await rawBalanceOf(db, from), '1000');
      expect((await db.query(AccountDb.entriesTable)).length, 0);
    });

    test('信用卡还款：来源卡出账、信用卡入账，两条等值同组', () async {
      final int bank = await insertAccountRow(db, name: '工资卡', balance: '5000');
      final int card = await insertAccountRow(
        db,
        kind: AccountKind.credit,
        name: '中信信用卡',
        balance: '2000',
      );

      await uow.run((DatabaseExecutor txn) async {
        await ledger.repay(
          txn,
          creditCardId: card,
          fromAccountId: bank,
          amount: 800,
          note: '还款',
        );
      });

      expect(await rawBalanceOf(db, bank), '4200.00');
      expect(await rawBalanceOf(db, card), '1200.00');

      final List<AccountEntryRecord> bankEntries =
          await AccountEntryDao().listForAccount(db, bank);
      final List<AccountEntryRecord> cardEntries =
          await AccountEntryDao().listForAccount(db, card);
      expect(bankEntries.first.amount, cardEntries.first.amount);
      expect(
        bankEntries.first.transferGroupId,
        cardEntries.first.transferGroupId,
      );
      expect(bankEntries.first.entryType, AccountEntryType.creditRepay);
      expect(cardEntries.first.entryType, AccountEntryType.creditRepay);
    });

    test('余额调整：正负都写一条 adjustment，方向与符号一致', () async {
      final int id = await insertAccountRow(db, balance: '500');

      await uow.run((DatabaseExecutor txn) async {
        await ledger.adjust(txn, accountId: id, delta: 70, reason: '补记');
      });
      expect(await rawBalanceOf(db, id), '570.00');

      await uow.run((DatabaseExecutor txn) async {
        await ledger.adjust(txn, accountId: id, delta: -90, reason: '对账');
      });
      expect(await rawBalanceOf(db, id), '480.00');

      final List<AccountEntryRecord> entries =
          await AccountEntryDao().listForAccount(db, id);
      expect(
        entries.every((AccountEntryRecord e) => e.entryType == AccountEntryType.adjustment),
        isTrue,
      );
      expect(
        entries.map((AccountEntryRecord e) => e.reason).toSet(),
        <String>{'补记', '对账'},
      );
    });

    test('调整不填原因被 CHECK 挡住并回滚（余额不变）', () async {
      final int id = await insertAccountRow(db, balance: '500');
      await expectThrows<DatabaseException>(
        () => uow.run((DatabaseExecutor txn) async {
          await ledger.adjust(txn, accountId: id, delta: 10, reason: '  ');
        }),
      );
      expect(await rawBalanceOf(db, id), '500');
      expect((await db.query(AccountDb.entriesTable)).length, 0);
    });

    test('投资账户：转入 / 转出联动净转入额，买入不动它', () async {
      final int invest = await insertAccountRow(
        db,
        kind: AccountKind.investment,
        type: AccountType.stockAccount,
        name: '华泰证券',
        netTransferIn: '1000',
      );
      final int bank = await insertAccountRow(db, name: '工资卡', balance: '5000');

      await uow.run((DatabaseExecutor txn) async {
        await ledger.transfer(txn, fromId: bank, toId: invest, amount: 2000, note: '银证转入');
      });
      expect(await rawBalanceOf(db, invest), '2000.00');
      expect(await rawNetTransferOf(db, invest), '3000');

      await uow.run((DatabaseExecutor txn) async {
        await ledger.debit(
          txn,
          accountId: invest,
          amount: 500,
          entryType: AccountEntryType.assetBuy,
          refType: 'az_asset',
        );
      });
      expect(await rawBalanceOf(db, invest), '1500.00');
      expect(await rawNetTransferOf(db, invest), '3000', reason: '买入不改净转入额');
    });
  });
}
