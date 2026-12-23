import 'package:provider/single_child_widget.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/category/category_dao.dart';
import 'package:yuan/database/flow/flow_dao.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/account/savings_account_controller.dart';
import 'package:yuan/service/user/user_controller.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/core/image_transaction.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/query_facade.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/core/startup_contract_check.dart';
import 'package:yuan/service/core/service_registry.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/flow/flow_catalog.dart';
import 'package:yuan/service/flow/flow_query_facade.dart';
import 'package:yuan/service/flow/flow_reimburse_service.dart';
import 'package:yuan/service/flow/flow_write_controller.dart';
import 'package:yuan/service/image/image_service.dart';
import 'package:yuan/service/ledger/az_asset_loan_service.dart';
import 'package:yuan/service/ledger/az_physical_trade_service.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/service/ledger/az_repayment_service.dart';
import 'package:yuan/service/ledger/az_other_invest_service.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';

import 'package:yuan/database/user/user_dao.dart';

/// 全局装配点。
///
/// 【项目检查 1 / 2 / 3 的落点】
///   · 功能接口（事务 / 资金 / 生命周期 / 查重 / 查询 / 图片 / 跨模块编排）
///     全部在这里**各建一份实例**，注入所有业务处理器并注册 Provider；
///     页面一律 `context.read<Xxx>()` 取用，与具体页面无关 —— 换掉整套
///     UI 不需要重写任何功能。
///   · 账户侧与资债侧拿的是**同一个** [UnitOfWork] 和 [AccountLedger]，
///     因此「债务处理 + 账户出账」能放进同一个事务，后者失败回滚前者。
///
/// 【契约】本装配点是《项目规范与契约.md》的执行点：架构三条（要-17 ~ 要-19 /
/// 硬-17 ~ 硬-19 / 契-16 ~ 契-18）与接口注释标准（要-20 / 硬-20 / 契-19）。
/// 新增模块 / 换页面前先读该文 2.4 / 2.5 / 三-D / 三-E / 4.3 / 4.4；
/// 本文件必须为 8 个功能接口各建且只建一份实例，否则即违约。
class Services {
  /// 页面一律 `context.read<XxxController>()` 取用。
  static Future<List<SingleChildWidget>> initServices(Database db) async {
    // ── 1. 数据层（无状态，全库一份）──────────────────────────────
    final userDao = UserInfoDao();
    final categoryDao = CategoryDao();
    final accountDao = AccountDao();
    final accountEntryDao = AccountEntryDao();
    final azDao = AzDao();
    final flowDao = FlowDao();

    // ── 2. 功能接口层（全库唯一实例，页面无关）────────────────────
    final uow = UnitOfWork(db);
    final uniqueness = const UniquenessService();
    final accountLedger = AccountLedger(accountEntryDao);
    final lifecycle = LifecycleService(
      accountDao: accountDao,
      categoryDao: categoryDao,
      azDao: azDao,
    );
    final queries = QueryFacade(
      entryDao: accountEntryDao,
      accountDao: accountDao,
      uniqueness: uniqueness,
    );
    final flowQueries = FlowQueryFacade(dao: flowDao);
    final images = ImageService.instance;
    final imageTx = ImageTransaction(uow, images);

    // ── 3. 共享账本（ChangeNotifier，页面 watch 它们）──────────────
    final userController = UserController(
      db,
      userDao,
      images: images,
      uow: uow,
      imageTx: imageTx,
    );
    await userController.load();

    final categoryController = CategoryController(
      db,
      categoryDao,
      images: images,
      uow: uow,
      lifecycle: lifecycle,
      uniqueness: uniqueness,
      imageTx: imageTx,
    );
    await categoryController.load();

    final accountController = AccountController(
      db,
      accountDao,
      accountEntryDao,
      uow: uow,
      lifecycle: lifecycle,
      uniqueness: uniqueness,
      queries: queries,
    );
    await accountController.load();

    final azController = AzController(db, azDao);
    await azController.load();

    final flowCatalog = FlowCatalog(db, flowDao, flowQueries);
    await flowCatalog.load();

    // ── 4. 业务处理器（薄层：校验 + 调功能接口 + 提交后刷新）────────
    final savings = SavingsAccountController(
      db,
      accountDao,
      accountEntryDao,
      accountController,
      uow: uow,
      ledger: accountLedger,
      uniqueness: uniqueness,
    );
    final credit = CreditCardAccountController(
      db,
      accountDao,
      accountEntryDao,
      accountController,
      uow: uow,
      ledger: accountLedger,
      uniqueness: uniqueness,
    );
    final azLoan = AzAssetLoanService(
      uow: uow,
      dao: azDao,
      refresh: () => azController.load(),
    );
    final azPhysicalTrade = AzPhysicalTradeService(
      uow: uow,
      dao: azDao,
      catalog: azController,
      ledger: accountLedger,
      lifecycle: lifecycle,
      refreshAccounts: (int id) =>
          accountController.refresh(touched: <int>{id}),
    );
    final azOtherInvest = AzOtherInvestService(
      uow: uow,
      dao: azDao,
      catalog: azController,
      ledger: accountLedger,
      refreshAccounts: (int id) =>
          accountController.refresh(touched: <int>{id}),
    );
    final azWrite = AzWriteController(
      db,
      azDao,
      azController,
      uow: uow,
      lifecycle: lifecycle,
      uniqueness: uniqueness,
      // 新增股票选择「本次扣款」时，同事务写账户 asset_buy 流水并在提交后刷新账户侧。
      ledger: accountLedger,
      refreshAccounts: (int id) =>
          accountController.refresh(touched: <int>{id}),
      loanServiceIn: azLoan,
      otherInvestIn: azOtherInvest,
      creditIn: credit,
    );
    final azStockTrade = AzStockTradeService(
      uow: uow,
      dao: azDao,
      catalog: azController,
      ledger: accountLedger,
      refreshAccounts: (int id) =>
          accountController.refresh(touched: <int>{id}),
    );
    final azFundTrade = AzFundTradeService(
      uow: uow,
      dao: azDao,
      catalog: azController,
      ledger: accountLedger,
      refreshAccounts: (int id) =>
          accountController.refresh(touched: <int>{id}),
    );
    final azRepayment = AzRepaymentService(
      uow: uow,
      azWrite: azWrite,
      ledger: accountLedger,
      refreshAccounts: () => accountController.load(),
    );

    // 收支侧：写入口与报销销账都注入同一个 uow；刷新只挂 afterCommit。
    final flowWrite = FlowWriteController(
      uow: uow,
      dao: flowDao,
      catalog: flowCatalog,
      ledger: accountLedger,
      accountController: accountController,
      imageTx: imageTx,
    );
    final flowReimburse = FlowReimburseService(
      uow: uow,
      dao: flowDao,
      catalog: flowCatalog,
    );

    // 软件只在打开时处理数据：启动这里对每张信用卡判一次跨账单日并归零
    // 方案 A 两列，不写任何流水、不做定时任务。登记挂卡分期时会在同一
    // 事务里再判一次（IF-A12），两处共用 CreditCardAccountController 的
    // 同一个 rollStatement 入口，不复制归零逻辑。
    await credit.rollAllStatements();

    // ── 5. 装配清单 + 启动期契约校验（第 2 / 6 项）────────────────
    // 服务定位器：把构造段产物收成一处，供清单按名取用（新增模块在此加字段）。
    // registry 是唯一真源：Provider 列表与校验实例清单都由它派生，
    // 装配点不再有第二份手写清单。
    final locator = ServiceLocator(
      uow: uow,
      userController: userController,
      categoryController: categoryController,
      accountController: accountController,
      azController: azController,
      savings: savings,
      credit: credit,
      azWrite: azWrite,
      azStockTrade: azStockTrade,
      azFundTrade: azFundTrade,
      azRepayment: azRepayment,
      azOtherInvest: azOtherInvest,
      azLoan: azLoan,
      azPhysicalTrade: azPhysicalTrade,
      accountLedger: accountLedger,
      lifecycle: lifecycle,
      uniqueness: uniqueness,
      queries: queries,
      imageTx: imageTx,
      flowCatalog: flowCatalog,
      flowWrite: flowWrite,
      flowQueries: flowQueries,
      flowReimburse: flowReimburse,
    );

    // 装配清单（唯一真源）：新增模块只加一行，Provider 注册与启动期校验
    // 实例清单都由它派生。ChangeNotifier 用 .notifier<T>()；其余用
    // ServiceEntry<T>()。T 即注册键；uowOf 描述该实例持有的事务编排器，
    // 供唯一性校验；label 只影响报错文案。
    final registry = <ServiceEntry<Object>>[
      // ↓ ChangeNotifier 子类：走 .notifier<T>()，注册成 ChangeNotifierProvider<T>。
      //   写成普通 ServiceEntry<T> 会触发 provider 的 debugCheckInvalidValueType 断言。
      ServiceEntry.notifier<UserController>(
          (l) => l.userController as UserController,
          uowOf: (l) => (l.userController as UserController).uow),
      ServiceEntry.notifier<CategoryController>(
          (l) => l.categoryController as CategoryController,
          uowOf: (l) => (l.categoryController as CategoryController).uow),
      ServiceEntry.notifier<AccountController>(
          (l) => l.accountController as AccountController,
          uowOf: (l) => (l.accountController as AccountController).uow),
      ServiceEntry.notifier<AzController>(
          (l) => l.azController as AzController,
          label: 'AzController(无uow注入)'),
      ServiceEntry.notifier<FlowCatalog>(
          (l) => l.flowCatalog as FlowCatalog,
          label: 'FlowCatalog(无uow注入)'),
      // ↓ 非 ChangeNotifier：走 Provider<T>.value。写成 .notifier<T>()
      //   会在编译期因 T extends ChangeNotifier 约束报错。
      ServiceEntry<SavingsAccountController>(SavingsAccountController,
          (l) => l.savings as SavingsAccountController,
          uowOf: (l) => (l.savings as SavingsAccountController).uowForCheck),
      ServiceEntry<CreditCardAccountController>(CreditCardAccountController,
          (l) => l.credit as CreditCardAccountController,
          uowOf: (l) => (l.credit as CreditCardAccountController).uowForCheck),
      ServiceEntry<AzWriteController>(AzWriteController,
          (l) => l.azWrite as AzWriteController,
          uowOf: (l) => (l.azWrite as AzWriteController).uow),
      ServiceEntry<UnitOfWork>(UnitOfWork, (l) => l.uow as UnitOfWork,
          label: 'uow(装配点)'),
      ServiceEntry<AccountLedger>(AccountLedger,
          (l) => l.accountLedger as AccountLedger, label: 'accountLedger'),
      ServiceEntry<LifecycleService>(LifecycleService,
          (l) => l.lifecycle as LifecycleService, label: 'lifecycle'),
      ServiceEntry<UniquenessService>(UniquenessService,
          (l) => l.uniqueness as UniquenessService, label: 'uniqueness'),
      ServiceEntry<QueryFacade>(QueryFacade, (l) => l.queries as QueryFacade,
          label: 'queries'),
      ServiceEntry<ImageTransaction>(ImageTransaction,
          (l) => l.imageTx as ImageTransaction, label: 'imageTx'),
      ServiceEntry<AzRepaymentService>(AzRepaymentService,
          (l) => l.azRepayment as AzRepaymentService,
          uowOf: (l) => (l.azRepayment as AzRepaymentService).uow),
      ServiceEntry<AzStockTradeService>(AzStockTradeService,
          (l) => l.azStockTrade as AzStockTradeService,
          uowOf: (l) => (l.azStockTrade as AzStockTradeService).uow),
      ServiceEntry<AzFundTradeService>(AzFundTradeService,
          (l) => l.azFundTrade as AzFundTradeService,
          uowOf: (l) => (l.azFundTrade as AzFundTradeService).uow),
      ServiceEntry<AzOtherInvestService>(AzOtherInvestService,
          (l) => l.azOtherInvest as AzOtherInvestService,
          uowOf: (l) => (l.azOtherInvest as AzOtherInvestService).uow),
      ServiceEntry<AzAssetLoanService>(AzAssetLoanService,
          (l) => l.azLoan as AzAssetLoanService,
          uowOf: (l) => (l.azLoan as AzAssetLoanService).uow),
      ServiceEntry<AzPhysicalTradeService>(AzPhysicalTradeService,
          (l) => l.azPhysicalTrade as AzPhysicalTradeService,
          uowOf: (l) => (l.azPhysicalTrade as AzPhysicalTradeService).uow),
      ServiceEntry<FlowWriteController>(FlowWriteController,
          (l) => l.flowWrite as FlowWriteController,
          uowOf: (l) => (l.flowWrite as FlowWriteController).uow),
      ServiceEntry<FlowReimburseService>(FlowReimburseService,
          (l) => l.flowReimburse as FlowReimburseService,
          uowOf: (l) => (l.flowReimburse as FlowReimburseService).uow),
      ServiceEntry<FlowQueryFacade>(FlowQueryFacade,
          (l) => l.flowQueries as FlowQueryFacade,
          label: 'flowQueries(只读)'),
    ];

    // Provider 列表由清单派生（原先是 20+ 行手写，漏注册是高频失误）。
    final list = <SingleChildWidget>[
      for (final e in registry)
        ?e.toProvider(locator),
    ];

    checkStartupContracts(
      uow,
      registryInstances(registry, locator),
      list,
      registry: registry,
    );
    return list;
  }
}
