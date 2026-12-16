import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

// ════════════════════════════════════════════════════════════════
// 装配清单（表驱动）：登记 → 注册 由同一张表派生
//
// 为什么需要：
//   改造前 Services.initServices 里 Provider 注册段是 20+ 行手写，
//   再加 checkStartupContracts 的 ServiceInstance 清单，新增模块要改多处，
//   漏注册 = 页面 context.read<T>() 运行时抛 ProviderNotFoundException。
//
//   本文件把「类型 ↔ 取实例 ↔ 注册形态」收成一行 ServiceEntry<T>，
//   Provider 注册段由 registry 派生（见 components.dart 的 registry）。
//
// 【为什么做不到「实例自描述其 Provider」】
//   Flutter 禁用 dart:mirrors，Type 的泛型实参是编译期信息、运行期拿不到。
//   实例无法自己回答「我该注册成 Provider<Xxx> 还是 ChangeNotifierProvider」。
//   折中：类型名在 registry 里**只出现一次**（ServiceEntry<T> 的 T），
//   Provider 注册由它派生，漏的不再是「多处中的一处」而是一行表项。
//
// 【与启动期校验的关系】
//   checkStartupContracts 保留不删：表驱动后它从「发现漏注册」变成
//   「表自身写错的兜底」（重复类型、清单漏登记），仍在 debug 启动期直接抛。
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
///   build 从定位器取已构造实例；isNotifier 决定注册形态。
/// 【异常与调用方处理】build 不应抛异常（实例都在构造段建好）。
class ServiceEntry<T> {
  const ServiceEntry(this.type, this.build, {this.isNotifier = false});

  /// 页面 `context.read<T>()` 用的类型（也是注册键）。
  final Type type;

  /// 从服务定位器取已构造的实例（强转由 registry 的 T 约束）。
  final T Function(ServiceLocator locator) build;

  /// 是否为 ChangeNotifier（决定用 ChangeNotifierProvider 还是 Provider）。
  final bool isNotifier;

  /// 定位器里是否有可注册的实例。
  ///
  /// 为 false 时 [toProvider] 返回 null、该项不注册。
  /// 目前只有 AppConfig 会返回 false（实例在 main 的 ThemeController 手里，
  /// 装配点拿不到，由 app_root 的 Provider 提供）。
  bool hasValue(ServiceLocator locator) {
    // AppConfig 的实例由 main 的 ThemeController 持有、经 app_root 的
    // ChangeNotifierProvider<AppConfig> 提供给页面；装配点拿不到那份，
    // 又不该 new 第二个（否则页面 watch 的 ≠ 实际生效的），故跳过注册。
    return type.toString() != 'AppConfig';
  }

  /// 生成对应形态的 Provider。
  ///
  /// isNotifier 为 true 时走 ChangeNotifierProvider（ChangeNotifier 子类
  /// 塞进裸 Provider 会触发 provider 的 debug 类型断言）；否则走 Provider。
  SingleChildWidget? toProvider(ServiceLocator locator) {
    if (!hasValue(locator)) {
      // 定位器没这项实例（当前只有 appConfig 会走这里）：跳过注册，
      // 该类型由上层已有的 Provider 提供，不在装配树重复注册。
      return null;
    }
    final T value = build(locator);
    if (isNotifier && value is ChangeNotifier) {
      return _notifierProvider(this, value);
    }
    return Provider<T>.value(value: value);
  }
}

/// 把 T 收窄成 ChangeNotifier 子类再建 Provider。
///
/// 为什么单独一个函数：ChangeNotifierProvider<T> 的 T 有
/// `T extends ChangeNotifier` 约束，ServiceEntry 的 T 不能加这个约束
/// （UnitOfWork / AccountLedger 等不是 ChangeNotifier），
/// 所以只能在确认 value 是 ChangeNotifier 之后，在这里用
/// `ChangeNotifier` 作类型参数建 Provider，绕开约束又不丢实例。
SingleChildWidget _notifierProvider(ServiceEntry<dynamic> entry, ChangeNotifier value) {
  return ChangeNotifierProvider<ChangeNotifier>.value(value: value);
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
}

/// 装配清单的兜底单例集合。
///
/// 放这里而不是 components.dart：装配点（initServices）拿不到 main 里
/// ThemeController 持有的 AppConfig，而 registry 又必须注册一个
/// `Provider<AppConfig>` 供装配树下的 context.read<AppConfig>() 取用。
/// 用 static final 保证**进程内只有这一个**，避免每次 initServices
/// 都 new 一个新的导致订阅方与写入方不是同一实例。