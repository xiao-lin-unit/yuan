import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/service/account/credit_statement_period.dart';

import '../support/az_flows.dart';
import '../support/db_harness.dart';

/// 账单周期滚动（IF-A09）与挂卡分期方案 A 校验（IF-A12 / 契-9 / 枚-10）。
///
/// 锁的是：归零只清两列快照且不写流水、周期键按 statement_day 推导；
/// 写负债侧之前先归零再校验「本期消费额 − 已办分期额」，通过后同事务累加；
/// 超额时负债侧与账户侧一起回滚；不挂卡分期不做校验。
void main() {
  late AzFlows f;
  setUp(() async => f = await AzFlows.create());
  tearDown(() async => f.dispose());

  Future<Map<String, Object?>> creditRow(int id) async => (await f.db.query(
        AccountDb.creditTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      )).first;

  Future<void> setCredit(
    int id, {
    String spent = '0',
    String installed = '0',
    String? periodKey,
  }) async =>
      f.db.update(
        AccountDb.creditTable,
        <String, Object?>{
          'current_period_spent': spent,
          'period_installed_amount': installed,
          if (periodKey != null) 'last_period_key': periodKey,
        },
        where: 'account_id = ?',
        whereArgs: <Object?>[id],
      );

  String currentPeriodKey() =>
      creditStatementPeriodOf(DateTime.now(), 5).key;

  group('账单周期滚动', () {
    test('跨账单日：只归零两列、更新周期键、不写任何流水', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '8000', installed: '3000', periodKey: '2020-01');
      await f.credit.rollStatement(card);

      final Map<String, Object?> row = await creditRow(card);
      expect(row['current_period_spent'], '0');
      expect(row['period_installed_amount'], '0');
      expect(row['last_period_key'], currentPeriodKey());
      // 归零不写流水，也不动 balance。
      expect((await f.entriesOf(card)).length, 0);
      expect(f.credit.catalog.byId(card)?.balance, 0.0);
    });

    test('本周期已滚动：幂等，不重复归零', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '5000', installed: '1000', periodKey: currentPeriodKey());
      await f.credit.rollStatement(card);
      final Map<String, Object?> row = await creditRow(card);
      expect(row['current_period_spent'], '5000');
      expect(row['period_installed_amount'], '1000');
    });

    test('rollAllStatements 对所有未归档信用卡跑同一入口', () async {
      final int a = await f.creditAccount(name: '卡A');
      final int b = await f.creditAccount(name: '卡B');
      await setCredit(a, spent: '2000', periodKey: '2020-01');
      await setCredit(b, spent: '3000', periodKey: '2020-01');
      await f.credit.rollAllStatements();
      expect((await creditRow(a))['current_period_spent'], '0');
      expect((await creditRow(b))['current_period_spent'], '0');
      expect((await creditRow(b))['last_period_key'], currentPeriodKey());
    });
  });

  group('方案 A 校验与累加', () {
    test('校验通过后同事务累加已办分期额', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '10000', installed: '2000', periodKey: currentPeriodKey());
      await f.uow.run((txn) async {
        await f.credit.validateInstallmentIn(
          txn,
          creditCardId: card,
          installmentAmount: 6000,
        );
      });
      final Map<String, Object?> row = await creditRow(card);
      expect(row['period_installed_amount'], '8000');
      expect(row['current_period_spent'], '10000');
    });

    test('超过本期可分期额被拒，三列与负债侧都不变', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '10000', installed: '6000', periodKey: currentPeriodKey());
      await expectThrows<ArgumentError>(() => f.uow.run((txn) async {
            await f.credit.validateInstallmentIn(
              txn,
              creditCardId: card,
              installmentAmount: 6000,
            );
          }));
      expect((await creditRow(card))['period_installed_amount'], '6000');
    });

    test('先归零再记本期消费：旧周期缓存不混入新周期额度', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '8000', installed: '3000', periodKey: '2020-01');
      // 刷卡动作内先判跨账单日归零，再让 append 把本期消费累加进去。
      await f.credit.spend(accountId: card, amount: 10000);
      final Map<String, Object?> row = await creditRow(card);
      expect(row['current_period_spent'], '10000',
          reason: '不能把上期 8000 一起累加进来');
      expect(row['period_installed_amount'], '0');
      expect(row['last_period_key'], currentPeriodKey());

      await f.uow.run((txn) async {
        await f.credit.validateInstallmentIn(
          txn,
          creditCardId: card,
          installmentAmount: 6000,
        );
      });
      expect((await creditRow(card))['period_installed_amount'], '6000');
    });

    test('校验前也判跨期：旧周期缓存不能凑出新周期的分期额度', () async {
      final int card = await f.creditAccount();
      await setCredit(card,
          spent: '10000', installed: '0', periodKey: '2020-01');
      await expectThrows<ArgumentError>(() => f.uow.run((txn) async {
            await f.credit.validateInstallmentIn(
              txn,
              creditCardId: card,
              installmentAmount: 6000,
            );
          }));
      // 校验失败整体回滚，归零也不落库；下次打开 / 操作会再判一次。
      final Map<String, Object?> row = await creditRow(card);
      expect(row['last_period_key'], '2020-01');
      expect(row['current_period_spent'], '10000');
    });

    test('createEntry：挂卡分期超额被拒，负债侧一起回滚', () async {
      final int card = await f.creditAccount();
      await setCredit(card, spent: '1000', periodKey: currentPeriodKey());
      await expectThrows<ArgumentError>(
          () => f.createInstallment(mountCreditcardId: card));
      expect(await f.countRows('az_liability_installment'), 0);
      expect(await f.countRows('az_liabilities'), 0);
      expect((await creditRow(card))['period_installed_amount'], '0');
    });

    test('createEntry：挂卡分期额度够则写入并累加，不挂卡跳过校验', () async {
      final int card = await f.creditAccount();
      await setCredit(card, spent: '10000', periodKey: currentPeriodKey());
      final int id = await f.createInstallment(mountCreditcardId: card);
      expect((await creditRow(card))['period_installed_amount'], '6000');
      final Map<String, Object?> sub =
          await f.debtSubRow('az_liability_installment', debtId: id);
      expect(sub['mount_creditcard_id'], card);

      // 普通分期不挂卡：卡上三列一动不动。
      final int plain = await f.createInstallment(name: '另一笔分期');
      expect(plain, isNot(id));
      expect((await creditRow(card))['period_installed_amount'], '6000');
    });
  });

  group('静态契约', () {
    String rd(String p) => File(p).readAsStringSync();

    test('唯一入口与装配点', () {
      final String c =
          rd('lib/service/account/credit_card_account_controller.dart');
      expect(c.contains('Future<void> rollStatement('), isTrue);
      expect(c.contains('Future<void> rollAllStatements('), isTrue);
      expect(c.contains('Future<void> validateInstallmentIn('), isTrue);
      expect(c.contains('await rollStatement(creditCardId);'), isTrue);
      expect(c.contains('Money.fromCents(installed + amountCents)'), isTrue);
      final String comp = rd('lib/components.dart');
      expect(comp.contains('creditIn: credit'), isTrue);
      expect(comp.contains('await credit.rollAllStatements();'), isTrue);
      final String w = rd('lib/service/ledger/az_controller.dart');
      expect(w.contains('cardService.validateInstallmentIn('), isTrue);
      expect(w.contains('负债按名称唯一'), isFalse);
      expect(w.contains('负债重名由 UniquenessService'), isFalse);
    });

    test('文档口径同步', () {
      expect(rd('doc/项目规范与契约.md').contains('统-25'), isTrue);
      expect(rd('doc/资产表结构草案.md').contains('E33'), isTrue);
    });
  });
}
