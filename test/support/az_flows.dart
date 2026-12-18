import 'package:sqflite/sqflite.dart';
import 'package:yuan/database/account/account_dao.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/service/ledger/az_physical_trade_service.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';

import 'account_fixtures.dart';
import 'db_harness.dart';

/// 服务层夹具：按 components.dart 的真实装配方式（同一份 uow / dao / catalog /
/// ledger / lifecycle）把「新增 + 交易」服务装到内存库上，让测试走的是
/// 页面调用的同一条路径，而不是绕过写入口直接拼 SQL。
class AzFlows {
  AzFlows._(
    this.db,
    this.dao,
    this.uow,
    this.catalog,
    this.ledger,
    this.lifecycle,
    this.credit,
    this.accountCatalog,
    this.write,
    this.stock,
    this.fund,
    this.physical,
    this.refreshed,
  );

  final Database db;
  final AzDao dao;
  final UnitOfWork uow;
  final AzController catalog;
  final AccountLedger ledger;
  final LifecycleService lifecycle;

  /// 信用卡方案 A / 账单周期的业务处理器（与 components.dart 同一装配）。
  final CreditCardAccountController credit;

  /// 账户侧共享账本，供信用卡业务处理器提交后刷新。
  final AccountController accountCatalog;
  final AzWriteController write;
  final AzStockTradeService stock;
  final AzFundTradeService fund;
  final AzPhysicalTradeService physical;

  /// 提交后被要求刷新的账户 id（页面的 refreshAccounts 回调在这里记账）。
  final List<int> refreshed;

  static Future<AzFlows> create() async {
    final Database db = await openTestDb();
    final AzDao dao = AzDao();
    final UnitOfWork uow = UnitOfWork(db);
    final AccountDao accountDao = AccountDao();
    final AccountEntryDao entryDao = AccountEntryDao();
    final AccountLedger ledger = AccountLedger(entryDao);
    final LifecycleService lifecycle = LifecycleService(azDao: dao);
    final AzController catalog = AzController(db, dao);
    await catalog.load();
    final AccountController accountCatalog = AccountController(
      db,
      accountDao,
      entryDao,
      uow: uow,
      lifecycle: lifecycle,
      uniqueness: const UniquenessService(),
    );
    await accountCatalog.load();
    final CreditCardAccountController credit = CreditCardAccountController(
      db,
      accountDao,
      entryDao,
      accountCatalog,
      uow: uow,
      ledger: ledger,
      uniqueness: const UniquenessService(),
    );

    final List<int> refreshed = <int>[];

    Future<void> refresh(int id) async => refreshed.add(id);

    return AzFlows._(
      db,
      dao,
      uow,
      catalog,
      ledger,
      lifecycle,
      credit,
      accountCatalog,
      AzWriteController(
        db,
        dao,
        catalog,
        uow: uow,
        lifecycle: lifecycle,
        uniqueness: const UniquenessService(),
        ledger: ledger,
        refreshAccounts: refresh,
        creditIn: credit,
      ),
      AzStockTradeService(
        uow: uow,
        dao: dao,
        catalog: catalog,
        ledger: ledger,
        refreshAccounts: refresh,
      ),
      AzFundTradeService(
        uow: uow,
        dao: dao,
        catalog: catalog,
        ledger: ledger,
        refreshAccounts: refresh,
      ),
      AzPhysicalTradeService(
        uow: uow,
        dao: dao,
        catalog: catalog,
        ledger: ledger,
        lifecycle: lifecycle,
        refreshAccounts: refresh,
      ),
      refreshed,
    );
  }

  Future<void> dispose() => db.close();

  // ── 账户 ────────────────────────────────────────────────────────
  Future<int> liquidAccount({
    String name = '工资卡',
    String balance = '10000',
  }) =>
      insertAccountRow(db, name: name, balance: balance);

  /// 信用卡账户（自动补 account_credit 次表，账单日默认 5 号）。
  Future<int> creditAccount({
    String name = '信用卡',
    String balance = '0',
    String creditLimit = '20000',
  }) =>
      insertAccountRow(
        db,
        kind: AccountKind.credit,
        type: AccountType.creditCard,
        name: name,
        balance: balance,
        creditLimit: creditLimit,
      );

  Future<int> investAccount({
    String name = '证券账户',
    String balance = '5000',
  }) =>
      insertAccountRow(
        db,
        kind: AccountKind.investment,
        type: AccountType.stockAccount,
        name: name,
        balance: balance,
      );

  // ── 新增（与页面同一个写入口）──────────────────────────────────
  Future<int> createStock({
    String code = '000001',
    String name = '平安银行',
    String costPrice = '10',
    num qty = 100,
  }) =>
      write.createEntry(
        AzSchema.byCode('A4')!,
        <String, Object?>{'name': name},
        <String, Object?>{
          'code': code,
          'cost_price': costPrice,
          'total_quantity': qty,
        },
      );

  Future<int> createFund({
    String code = '110020',
    String name = '沪深300ETF',
    String nav = '1.5',
    num qty = 1000,
  }) =>
      write.createEntry(
        AzSchema.byCode('A5')!,
        <String, Object?>{'name': name},
        <String, Object?>{
          'code': code,
          'current_nav': nav,
          'cost_nav': nav,
          'quantity': qty,
        },
      );

  Future<int> createProperty({
    String name = '自住房',
    String purchase = '2000000',
    String value = '2500000',
  }) =>
      write.createEntry(
        AzSchema.byCode('A7')!,
        <String, Object?>{'name': name},
        <String, Object?>{
          'purchase_amount': purchase,
          'current_value': value,
        },
      );

  Future<int> createLoan({
    String name = '房贷',
    String amount = '100000',
    String fee = '1000',
    String method = 'equal_installment',
    num terms = 12,
    /// 年利率按小数存库（页面 percent 字段写过库前会 /100），4.8% 传 0.048。
    num rate = 0.048,
    int? accountId,
    int? startMs,
    num repayDay = 10,
  }) =>
      write.createEntry(
        AzSchema.byCode('贷款')!,
        <String, Object?>{
          'name': name,
          'icon_key': 'accounts',
          'start_date': startMs ?? DateTime.now().millisecondsSinceEpoch,
          'link_account_id': ?accountId,
          // 一次性还清 / 随借随还的结束时间在主表，按期类由期数推出。
          if (method == 'lump_sum' || method == 'revolving')
            'end_date': startMs ?? DateTime.now().millisecondsSinceEpoch,
        },
        <String, Object?>{
          'loan_amount': amount,
          'service_fee': fee,
          'repay_method': method,
          'annual_rate': rate,
          'total_terms': terms,
          'term_unit': 'month',
          'repay_day': repayDay,
        },
      );

  Future<int> createInstallment({
    String name = '手机分期',
    String amount = '6000',
    num terms = 6,
    num repayDay = 5,
    num annualRate = 0,
    num perTermFeeRate = 0,
    int? mountCreditcardId,
    int? accountId,
    int? startMs,
  }) =>
      write.createEntry(
        AzSchema.byCode('分期')!,
        <String, Object?>{
          'name': name,
          'start_date': startMs ?? DateTime.now().millisecondsSinceEpoch,
          'link_account_id': ?accountId,
        },
        <String, Object?>{
          'installment_amount': amount,
          'total_terms': terms,
          'repay_day': repayDay,
          'annual_rate': annualRate,
          'per_term_fee_rate': perTermFeeRate,
          'mount_creditcard_id': ?mountCreditcardId,
        },
      );

  // ── 读库 ────────────────────────────────────────────────────────
  Future<Map<String, Object?>> assetRow(int id) async => (await db.query(
        'az_assets',
        where: 'id = ?',
        whereArgs: <Object?>[id],
      ))
          .first;

  Future<Map<String, Object?>> debtRow(int id) async => (await db.query(
        'az_liabilities',
        where: 'id = ?',
        whereArgs: <Object?>[id],
      ))
          .first;

  Future<Map<String, Object?>> subRow(String table, {required int assetId}) async =>
      (await db.query(
        table,
        where: 'asset_id = ?',
        whereArgs: <Object?>[assetId],
      ))
          .first;

  Future<Map<String, Object?>> debtSubRow(String table, {required int debtId}) async =>
      (await db.query(
        table,
        where: 'liability_id = ?',
        whereArgs: <Object?>[debtId],
      ))
          .first;

  Future<List<Map<String, Object?>>> repayPlans(String table, int debtId) =>
      db.query(
        table,
        where: 'liability_id = ?',
        whereArgs: <Object?>[debtId],
        orderBy: 'id ASC',
      );

  Future<List<Map<String, Object?>>> entriesOf(int accountId) => db.query(
        AccountDb.entriesTable,
        where: 'account_id = ?',
        whereArgs: <Object?>[accountId],
        orderBy: 'id ASC',
      );

  Future<int> countRows(
    String table, {
    String where = '1 = 1',
    List<Object?> args = const <Object?>[],
  }) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table WHERE $where',
      args,
    );
    return (rows.first['c'] as num).toInt();
  }

  Future<String> balanceOf(int accountId) => rawBalanceOf(db, accountId);

  Future<List<Map<String, Object?>>> buys(String table, int assetId) => db.query(
        table,
        where: 'asset_id = ?',
        whereArgs: <Object?>[assetId],
        orderBy: 'id ASC',
      );
}
