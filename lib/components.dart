import 'package:provider/single_child_widget.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yuan/components/components.dart' show AppConfig;
import 'package:yuan/database/account/account_dao.dart';
import 'package:yuan/database/account/account_entry_dao.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/category/category_dao.dart';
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

    // ── 5. 启动期契约校验（第 2 / 6 项）───────────────────────────
    // uow 唯一性 + Provider 注册一致性：debug 下直接抛，release 只上报。
    // 描述符由装配点如实填写（Flutter 禁用 dart:mirrors，显式最可靠）。
    // 服务定位器：把构造段产物收成一处，供清单按名取用（新增模块在此加字段）。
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
    );

    // 装配清单（唯一真源）：新增模块只加一行，Provider 注册由此派生。
    // isNotifier 决定注册形态；type 与 as 转换的 T 必须一致（写错派生即暴露）。
    final registry = <ServiceEntry<Object>>[
      // AppConfig 取装配点已构造的那份：它既被 registry 注册给页面
      // context.watch<AppConfig>()，又被 initServices 本地变量 config 用作
      // MaterialApp 的初始主题/语言。在这里 new 第二个实例会让页面订阅的
      // 配置和实际生效的配置不是同一个对象（改设置不刷新）。
      // AppConfig 不在此注册：它由 main 的 ThemeController 持有，并经
      // app_root 的 ChangeNotifierProvider<AppConfig> 提供给页面。
      // locator.appConfig 为 null 时 toProvider 返回 null 自动跳过，
      // 避免 new 出第二个实例导致「页面 watch 的 ≠ 实际生效的」。
      // ↓ ChangeNotifier 子类：必须 isNotifier: true，走 ChangeNotifierProvider。
      //   漏标会被 provider 的 debugCheckInvalidValueType 直接抛错。
      ServiceEntry<UserController>(UserController, (l) => l.userController as UserController, isNotifier: true),
      ServiceEntry<CategoryController>(CategoryController, (l) => l.categoryController as CategoryController, isNotifier: true),
      ServiceEntry<AccountController>(AccountController, (l) => l.accountController as AccountController, isNotifier: true),
      ServiceEntry<AzController>(AzController, (l) => l.azController as AzController, isNotifier: true),
      // ↓ 非 ChangeNotifier：走 Provider。标成 isNotifier 会编译期报错
      //   （_notifierProvider 的 T extends ChangeNotifier 约束）。
      ServiceEntry<SavingsAccountController>(SavingsAccountController, (l) => l.savings as SavingsAccountController),
      ServiceEntry<CreditCardAccountController>(CreditCardAccountController, (l) => l.credit as CreditCardAccountController),
      ServiceEntry<AzWriteController>(AzWriteController, (l) => l.azWrite as AzWriteController),
      ServiceEntry<UnitOfWork>(UnitOfWork, (l) => l.uow as UnitOfWork),
      ServiceEntry<AccountLedger>(AccountLedger, (l) => l.accountLedger as AccountLedger),
      ServiceEntry<LifecycleService>(LifecycleService, (l) => l.lifecycle as LifecycleService),
      ServiceEntry<UniquenessService>(UniquenessService, (l) => l.uniqueness as UniquenessService),
      ServiceEntry<QueryFacade>(QueryFacade, (l) => l.queries as QueryFacade),
      ServiceEntry<ImageTransaction>(ImageTransaction, (l) => l.imageTx as ImageTransaction),
      ServiceEntry<AzRepaymentService>(AzRepaymentService, (l) => l.azRepayment as AzRepaymentService),
      ServiceEntry<AzStockTradeService>(AzStockTradeService, (l) => l.azStockTrade as AzStockTradeService),
      ServiceEntry<AzFundTradeService>(AzFundTradeService, (l) => l.azFundTrade as AzFundTradeService),
      ServiceEntry<AzOtherInvestService>(AzOtherInvestService, (l) => l.azOtherInvest as AzOtherInvestService),
      ServiceEntry<AzAssetLoanService>(AzAssetLoanService, (l) => l.azLoan as AzAssetLoanService),
      ServiceEntry<AzPhysicalTradeService>(AzPhysicalTradeService, (l) => l.azPhysicalTrade as AzPhysicalTradeService),
    ];

    // Provider 列表由清单派生（原先是 20+ 行手写，漏注册是高频失误）。
    final list = <SingleChildWidget>[
      for (final e in registry)
        if (e.toProvider(locator) case final w?) w,
    ];

    checkStartupContracts(
      uow,
      <ServiceInstance>[
        ServiceInstance(UserController, userController, uow: userController.uow),
        ServiceInstance(CategoryController, categoryController,
            uow: categoryController.uow),
        ServiceInstance(AccountController, accountController,
            uow: accountController.uow),
        ServiceInstance(SavingsAccountController, savings,
            uow: savings.uowForCheck),
        ServiceInstance(CreditCardAccountController, credit,
            uow: credit.uowForCheck),
        ServiceInstance(AzController, azController, name: 'AzController(无uow注入)'),
        ServiceInstance(AzWriteController, azWrite, uow: azWrite.uow),
        ServiceInstance(AzAssetLoanService, azLoan, uow: azLoan.uow),
        ServiceInstance(AzPhysicalTradeService, azPhysicalTrade,
            uow: azPhysicalTrade.uow),
        ServiceInstance(AzOtherInvestService, azOtherInvest,
            uow: azOtherInvest.uow),
        ServiceInstance(AzStockTradeService, azStockTrade,
            uow: azStockTrade.uow),
        ServiceInstance(AzFundTradeService, azFundTrade,
            uow: azFundTrade.uow),
        ServiceInstance(AzRepaymentService, azRepayment,
            uow: azRepayment.uow),
        ServiceInstance(UnitOfWork, uow, name: 'uow(装配点)'),
        ServiceInstance(AccountLedger, accountLedger, name: 'accountLedger'),
        ServiceInstance(LifecycleService, lifecycle, name: 'lifecycle'),
        ServiceInstance(UniquenessService, uniqueness, name: 'uniqueness'),
        ServiceInstance(QueryFacade, queries, name: 'queries'),
        ServiceInstance(ImageTransaction, imageTx, name: 'imageTx'),
      ],
      list,
      registry: registry,
    );
    return list;
  }
}
