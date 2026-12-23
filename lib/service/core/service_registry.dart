import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:yuan/service/core/unit_of_work.dart';

// ════════════════════════════════════════════════════════════════
// 装配清单（表驱动）：登记 → 注册 由同一张表派生
//
// 为什么需要：
//   改造前 Services.initServices 里 Provider 注册段是 20+ 行手写，
//   再加 checkStartupContracts 的 ServiceInstance 清单，新增模块要改多处，
//   漏注册 = 页面 context.read<T>() 运行时抛 ProviderNotFoundException。
//
//   本文件把「类型 ↔ 取实例 ↔ 注册形态 ↔ uow 归属」收成一行
//   ServiceEntry<T>；Provider 注册段与启动期校验的 ServiceInstance
//   清单都由 registry 派生（见 components.dart 的 registry）。
//
// 【为什么做不到「实例自描述其 Provider」】
//   Flutter 禁用 dart:mirrors，Type 的泛型实参是编译期信息、运行期拿不到。
//   实例无法自己回答「我该注册成 Provider<Xxx> 还是 ChangeNotifierProvider」。
//   折中：类型名在 registry 里**只出现一次**（ServiceEntry<T> 的 T），
//   Provider 注册由它派生，漏的不再是「多处中的一处」而是一行表项。
//
// 【与启动期校验的关系】
//   checkStartupContracts 保留不删：表驱动后它从「发现漏注册」变成
//   「表自身写错的兜底」（重复类型、清单与派生实例不等价、uow 非同一实例），
//   仍在 debug 启动期直接抛。
//
// 【ServiceLocator 为什么用 Object 存】
//   让本文件不 import 任何业务类型，避免与 components.dart 形成耦合/环。
//   强类型在 components.dart 的 registry 里由 ServiceEntry<T> 的 T 保证——
//   build 返回 (l) => l.uow as UnitOfWork，as 写错在派生 Provider 时会暴露。
//
// 【为什么 ChangeNotifier 必须走 ChangeNotifierProvider】
//   provider 包的 Provider.value 在 debug 下有 debugCheckInvalidValueType
//   断言：塞进去的值若是 Listenable/Stream 会直接抛
//   "Tried to use Provider with a subtype of Listenable/Stream"。
//   AppConfig / UserController / CategoryController / AccountController /
//   AzController 都是 ChangeNotifier（页面用 context.watch 订阅刷新），
//   必须走 ChangeNotifierProvider，不能统一用 Provider。
// ════════════════════════════════════════════════════════════════

/// 【所属模块】service/core · 装配清单
/// 【实现功能】一个服务在装配点的描述符：取实例 + 注册形态。
/// 【使用限制】只由 components.dart 的 registry 清单构造；运行期不用。
/// 【入参与结果】T 为页面 context.read<T>() 用的类型（注册键）；
///   build 从定位器取已构造实例；构造方式决定注册形态；
///   uowOf / label 供启动期校验派生 ServiceInstance（见 startup_contract_check）。
/// 【异常与调用方处理】build 不应抛异常（实例都在构造段建好）。
class ServiceEntry<T> {
  /// 普通服务：以 `Provider<T>.value` 注册（T 无约束）。
  const ServiceEntry(this.type, this.build, {this.uowOf, this.label})
      : _factory = null;

  const ServiceEntry._notifier(
    this.type,
    this.build,
    this._factory, {
    this.uowOf,
    this.label,
  });

  /// 页面 `context.read<T>()` 用的类型（也是注册键）。
  final Type type;

  /// 从服务定位器取已构造的实例（强转由 registry 的 T 约束）。
  final T Function(ServiceLocator locator) build;

  /// 该实例实际持有的 UnitOfWork，供启动期唯一性校验；
  /// 未注入 uow 的服务留 null（如 AzController 与多数功能接口）。
  final UnitOfWork? Function(ServiceLocator locator)? uowOf;

  /// 报错文案里的可读名；为空时用 type.toString()。
  final String? label;

  /// 构造时固化的 Provider 工厂；仅 ChangeNotifier 项使用。
  final SingleChildWidget Function(ServiceLocator)? _factory;

  /// ChangeNotifier 子类专用构造。
  ///
  /// 【为什么必须是 static 泛型工厂，而不能在 toProvider 里写】
  ///   ChangeNotifierProvider<T> 的 T 带 `T extends ChangeNotifier` 约束，
  ///   本类 ServiceEntry<T> 的 T 不能加这个约束（UnitOfWork / AccountLedger
  ///   不是 ChangeNotifier）。若退化成 ChangeNotifierProvider<ChangeNotifier>，
  ///   4 个 Controller 会全注册成同一个 ChangeNotifier 类型：
  ///   context.read<UserController>() 找不到，启动期校验同时报
  ///   「缺注册 4 个 Controller」+「重复注册 ChangeNotifier×4」。
  ///   把约束放在这个静态方法签名上，T 就是调用点写的具体类型，
  ///   在闭包里原样透传给 ChangeNotifierProvider<T>，注册键才精确。
  static ServiceEntry<T> notifier<T extends ChangeNotifier>(
    T Function(ServiceLocator locator) build, {
    UnitOfWork? Function(ServiceLocator locator)? uowOf,
    String? label,
  }) {
    return ServiceEntry<T>._notifier(
      T,
      build,
      (l) => ChangeNotifierProvider<T>.value(value: build(l)),
      uowOf: uowOf,
      label: label,
    );
  }

  /// 定位器里是否有可注册的实例。
  ///
  /// 为 false 时 [toProvider] 返回 null、该项不注册。
  /// 目前只有 AppConfig 会返回 false（实例在 main 的 ThemeController 手里，
  /// 装配点拿不到，由 app_root 的 Provider 提供）。
  bool hasValue(ServiceLocator locator) {
    return type.toString() != 'AppConfig';
  }

  /// 生成对应形态的 Provider；无实例可注册时返回 null（派生处跳过）。
  ///
  /// ChangeNotifier 项走构造时固化的工厂（T 精确）；其余走 Provider<T>.value。
  /// 裸 Provider 塞 ChangeNotifier 会触发 provider 的
  /// debugCheckInvalidValueType 断言，所以两类形态必须分开。
  SingleChildWidget? toProvider(ServiceLocator locator) {
    if (!hasValue(locator)) return null;
    final factory = _factory;
    if (factory != null) return factory(locator);
    return Provider<T>.value(value: build(locator));
  }
}

/// 【所属模块】service/core · 装配清单
/// 【实现功能】装配点构造段的产物集合，供 ServiceEntry.build 按名取用，
///   避免清单表反向依赖 Services 的局部变量。字段以 Object 存，
///   强类型由 registry 里 ServiceEntry<T> 的 as 转换保证。
/// 【使用限制】只在 initServices 构造段填好一次，之后只读。
/// 【入参与结果】字段即各已构造实例；uow 为装配点那份事务编排器。
/// 【异常与调用方处理】取用前必须已赋值（构造段顺序在前）。
class ServiceLocator {
  const ServiceLocator({
    required this.uow,
    this.appConfig,
    required this.userController,
    required this.categoryController,
    required this.accountController,
    required this.azController,
    required this.savings,
    required this.credit,
    required this.azWrite,
    required this.azStockTrade,
    required this.azFundTrade,
    required this.azRepayment,
    required this.azOtherInvest,
    required this.azLoan,
    required this.azPhysicalTrade,
    required this.accountLedger,
    required this.lifecycle,
    required this.uniqueness,
    required this.queries,
    required this.imageTx,
    this.flowCatalog,
    this.flowWrite,
    this.flowQueries,
    this.flowReimburse,
  });

  final Object uow;

  /// 组件库的全局配置覆盖值（可空）。
  ///
  /// 为 null 时 registry 会**跳过 AppConfig 注册**（见 toProvider 的返回）。
  ///
  /// 为什么默认不注册：AppConfig 由 main 里 ThemeController 持有，并经
  /// app_root 的 ChangeNotifierProvider<AppConfig> 提供给页面。装配点
  /// initServices 拿不到那份实例，若在这里 new 一个，页面 watch 到的
  /// 配置和真正生效的配置就不是同一个对象（改设置不刷新）。
  /// 若将来装配点能拿到那份实例，从这里传入即可自动纳入 registry。
  final Object? appConfig;
  final Object userController;
  final Object categoryController;
  final Object accountController;
  final Object azController;
  final Object savings;
  final Object credit;
  final Object azWrite;
  final Object azStockTrade;
  final Object azFundTrade;
  final Object azRepayment;
  final Object azOtherInvest;
  final Object azLoan;
  final Object azPhysicalTrade;
  final Object accountLedger;
  final Object lifecycle;
  final Object uniqueness;
  final Object queries;
  final Object imageTx;

  /// 收支模块装配产物（新增模块在此加字段，registry 仍是一张表）。
  final Object? flowCatalog;
  final Object? flowWrite;
  final Object? flowQueries;
  final Object? flowReimburse;
}
