import 'package:flutter/foundation.dart' show kDebugMode, FlutterError, FlutterErrorDetails, ErrorDescription;
import 'package:provider/single_child_widget.dart';
import 'package:yuan/service/core/service_registry.dart';
import 'package:yuan/service/core/unit_of_work.dart';

// ════════════════════════════════════════════════════════════════
// 启动期契约校验（第 2 / 6 项的落点）
//
// 为什么需要：
//   ① 第 2 项 —— 若干 Controller 的构造留了 `uow ?? UnitOfWork(db)` 后备
//      （方便单测）。生产路径若绕过 Services.initServices 自行 new
//      Controller，就会各自 new 出独立 UnitOfWork：Zone 传递的事务互不可见，
//      「债务处理 + 账户出账」不再共进退，而且不报错，只在真实写库时
//      表现为"另一半没回滚"。这类问题必须启动期暴露。
//   ② 第 6 项 —— initServices 尾部那张手写 Provider 列表有 20+ 行，
//      新增模块时"构造了实例但忘了注册"是高频失误，后果是页面
//      context.read<Xxx>() 运行时抛 ProviderNotFoundException，
//      定位成本远高于启动期一行报错。现在 Provider 列表与本校验的
//      ServiceInstance 清单都由同一张 registry 派生（见
//      [registryInstances]），装配点不再有第二份手写清单。
//
// 【必须看懂】Provider 的 runtimeType 不是 `Provider<T>`，而是
//   `_ValueInheritedProvider<UnitOfWork>`（.value 构造）或
//   `_CreateInheritedProvider<AppConfig>`（create 构造）这类**实现类名**。
//   因此不能用 "Provider<" 去 indexOf 匹配 —— 那样会匹配失败或截到实现类名，
//   导致"明明注册了却报缺注册"的假阳性。这里改为：取**最外层**泛型参数，
//   再剥掉 `.value` / `?` 等后缀，得到与 `Type.toString()` 同形的规范名。
// ════════════════════════════════════════════════════════════════

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】一个已构造实例及其被注入的 UnitOfWork 的显式描述。
/// 【使用限制】只由 Services.initServices 构造；name 仅用于报错文案。
/// 【入参与结果】type 为注册/取用类型，instance 为实例本身，
///   uow 为该实例实际持有的 UnitOfWork（没注入 uow 的实例填 null）。
/// 【异常与调用方处理】无异常。
class ServiceInstance {
  /// 【所属模块】service/core · 启动期契约校验
  /// 【实现功能】记录一个待校验的已构造实例。
  /// 【使用限制】仅装配点使用。
  /// 【入参与结果】见类注释。
  /// 【异常与调用方处理】无异常。
  const ServiceInstance(this.type, this.instance, {this.name, this.uow});

  /// 页面 `context.read<T>()` 用的类型。
  final Type type;

  /// 实例本身（用于 identical 判定唯一性）。
  final Object instance;

  /// 报错文案里的可读名；为空时用 type.toString()。
  final String? name;

  /// 该实例实际持有的 UnitOfWork；未注入 uow 的实例为 null。
  final UnitOfWork? uow;

  String get label => name ?? type.toString();
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】从装配清单派生启动期校验用的已构造实例清单。
///   这是「构造 → 登记 → 注册」同一张表驱动的最后一环：装配点不再手写
///   ServiceInstance 列表，漏写某一项在结构上就不可能发生。
/// 【使用限制】必须在 locator 构造段填好之后调用；只由 Services.initServices
///   调用一次，结果直接传给 [checkStartupContracts]。
/// 【入参与结果】registry 为唯一真源清单，locator 为构造段产物；返回
///   `List<ServiceInstance>`，与可注册表项一一对应（[ServiceEntry.hasValue]
///   为 false 的项——目前只有 AppConfig——不参与校验）。
/// 【异常与调用方处理】build / uowOf 回调不应抛异常（实例都已构造好）；
///   若抛异常由 [checkStartupContracts] 按环境决定抛或上报。
List<ServiceInstance> registryInstances(
  List<ServiceEntry<Object>> registry,
  ServiceLocator locator,
) =>
    <ServiceInstance>[
      for (final ServiceEntry<Object> e in registry)
        if (e.hasValue(locator))
          ServiceInstance(
            e.type,
            e.build(locator),
            name: e.label,
            uow: e.uowOf?.call(locator),
          ),
    ];

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】在 Services.initServices 返回前做两项一致性校验：
///   ① 所有注入到业务处理器的 UnitOfWork 必须与装配点那份 identical；
///   ② 已构造实例对应的 Provider 类型必须都已注册、且不重复注册。
/// 【使用限制】只在装配点末尾调用一次，不要在运行期反复调用。
/// 【入参与结果】instances 由 [registryInstances] 从 registry 派生（装配点
///   不再手写），providers 为待返回列表，uow 为装配点新建的那份事务编排器。
///   通过时静默返回。
/// 【异常与调用方处理】kDebugMode 下抛 ArgumentError（文案列出缺漏项），
///   让开发期立即暴露；release 下只经 FlutterError.reportError 上报、
///   不阻断启动——契约校验不应成为线上闪退的新来源。装配点无需 catch。
void checkStartupContracts(
  UnitOfWork uow,
  List<ServiceInstance> instances,
  List<SingleChildWidget> providers, {
  List<ServiceEntry<Object>>? registry,
}) {
  void run() {
    _checkUnitOfWorkSingleton(uow, instances);
    _checkProviderRegistry(instances, providers);
    if (registry != null) _checkRegistrySelfConsistency(registry, instances);
  }

  if (!kDebugMode) {
    // release：只上报，不阻断启动。
    try {
      run();
    } catch (e) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: e,
        library: 'startup_contract_check',
        context: ErrorDescription(
            '启动期契约校验（release 仅上报，不阻断启动）'),
      ));
    }
    return;
  }
  // debug / profile：直接抛，开发期立刻暴露。
  run();
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】校验注入各处理器的 UnitOfWork 与装配点那份是同一实例。
/// 【使用限制】内部函数；[ServiceInstance.uow] 由 registry 的 uowOf 派生。
/// 【入参与结果】不一致时抛 ArgumentError，文案列出哪些处理器用了别的实例。
/// 【异常与调用方处理】由 checkStartupContracts 按环境决定抛或上报。
void _checkUnitOfWorkSingleton(
  UnitOfWork uow,
  List<ServiceInstance> instances,
) {
  final offenders = <String>[];
  for (final s in instances) {
    final held = s.uow;
    if (held == null) continue;
    if (!identical(held, uow)) {
      offenders.add('${s.label}(持有的不是装配点那份 uow)');
    }
  }
  if (offenders.isEmpty) return;
  throw ArgumentError(
    '启动期契约校验失败：UnitOfWork 必须是全库唯一实例，但以下位置用的是别的实例'
    '（多半是走了 `uow ?? UnitOfWork(db)` 后备，或自行 new 了 Controller）：'
    '${offenders.join(" / ")}。'
    '请在 Services.initServices 里构造并注入装配点那份 uow。',
  );
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】Provider 注册一致性：已构造实例都必须有对应 Provider，且不重复。
/// 【使用限制】内部函数；instances[].type 必须与页面 context.read<T>() 的 T 一致
///   （Controller 用具体类型，功能接口用抽象类型）。
/// 【入参与结果】缺注册或重复注册时抛 ArgumentError，文案列出具体类型名。
/// 【异常与调用方处理】同 _checkUnitOfWorkSingleton。
void _checkProviderRegistry(
  List<ServiceInstance> instances,
  List<SingleChildWidget> providers,
) {
  final registered = <String, int>{};
  for (final p in providers) {
    final t = providerTypeOf(p);
    if (t == null) continue;
    final k = t.toString();
    registered[k] = (registered[k] ?? 0) + 1;
  }
  final missing = <String>[];
  for (final s in instances) {
    if (!registered.containsKey(s.type.toString())) missing.add(s.label);
  }
  final dup = registered.entries
      .where((e) => e.value > 1)
      .map((e) => '${e.key}×${e.value}')
      .toList();
  if (missing.isEmpty && dup.isEmpty) return;

  final buf = StringBuffer('启动期契约校验失败：Provider 注册表与已构造实例不一致。');
  if (missing.isNotEmpty) {
    buf.write(' 缺注册（页面 context.read 会在运行时抛 ProviderNotFoundException）：'
        '${missing.join(", ")}。');
  }
  if (dup.isNotEmpty) {
    buf.write(' 重复注册（后注册的会被忽略）：${dup.join(", ")}。');
  }
  buf.write(' 请在 Services.initServices 尾部的 Provider 列表补齐。');
  throw ArgumentError(buf.toString());
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】取 SingleChildWidget 实际注册的 Provider 类型名。
/// 【使用限制】内部函数；不依赖 Provider 的实现类名，只认泛型实参。
/// 【入参与结果】返回规范化的类型名（与 `Type.toString()` 同形）；
///   取不到泛型实参时返回 null（调用方跳过该项）。
/// 【异常与调用方处理】不抛异常。
Type? providerTypeOf(SingleChildWidget p) {
  // runtimeType.toString() 的真实形态（provider 包 6.x）：
  //   .value 构造  -> "_ValueInheritedProvider<UnitOfWork>"
  //   create 构造  -> "_CreateInheritedProvider<AppConfig>"（或同类实现类名）
  //   ProxyProvider -> 泛型可能有多个实参，取第一个（被提供/被消费的类型）
  // 注意：**不会**是 "Provider<X>" / "ChangeNotifierProvider<X>"，
  // 所以绝不能用 "Provider<" 这类前缀去匹配 —— 那是本文件早期版本的 bug，
  // 会让全部注册项都解析失败，表现为"明明注册了却报缺注册"。
  final s = p.runtimeType.toString();
  final open = s.indexOf('<');
  if (open < 0) return null;
  final close = s.indexOf('>', open + 1);
  final inner = (close < 0 ? s.substring(open + 1) : s.substring(open + 1, close))
      .trim();
  if (inner.isEmpty) return null;
  // 多泛型实参（如 ProxyProvider<A, B>）取第一个：它就是被提供的类型。
  final comma = inner.indexOf(',');
  final name = (comma < 0 ? inner : inner.substring(0, comma)).trim();
  if (name.isEmpty) return null;
  // 剥掉可能残留的构造后缀（`.value` 等）与可空标记，保证与 Type.toString 同形。
  final cleaned = name.replaceAll('.value', '').replaceAll('?', '').trim();
  return cleaned.isEmpty ? null : _TypeName(cleaned);
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】用类型名充当比对键（Dart 不能从 String 得 Type）。
/// 【使用限制】仅本文件内部作 Map 键与文案使用；不要当作真实 Type 做 is 判定。
/// 【入参与结果】见 [Type.toString]。
/// 【异常与调用方处理】无异常。
class _TypeName implements Type {
  const _TypeName(this._n);
  final String _n;
  @override
  String toString() => _n;
}

/// 【所属模块】service/core · 启动期契约校验
/// 【实现功能】表驱动后的「清单自洽检查」：校验 registry 自身没写错。
///   ① 清单不能为空；② 类型不能重复；③ registry 的可注册类型集合与
///   instances 的类型集合**双向相等**（漏写任一边都报错，避免校验覆盖缺口）。
/// 【使用限制】仅由 checkStartupContracts 在传了 registry 时调用。
/// 【入参与结果】registry 为装配清单；instances 为派生出的启动期校验实例清单。
/// 【异常与调用方处理】不合规直接抛 ArgumentError（debug 阻断启动）。
void _checkRegistrySelfConsistency(
  List<ServiceEntry<Object>> registry,
  List<ServiceInstance> instances,
) {
  if (registry.isEmpty) {
    throw ArgumentError('装配清单 registry 为空：Provider 注册将全部缺失。');
  }
  final seen = <Type>{};
  final dup = <Type>[];
  for (final e in registry) {
    if (!seen.add(e.type)) dup.add(e.type);
  }
  if (dup.isNotEmpty) {
    throw ArgumentError(
        '装配清单 registry 存在重复类型：$dup —— 同名 Provider 后者覆盖前者。');
  }
  final regTypes = seen;
  // 上游提供的类型（由 main / app_root 注册，装配树刻意不注册）不参与比对。
  const providedUpstream = <String>{'AppConfig'};
  final Set<String> regNames = regTypes
      .map((Type t) => t.toString())
      .where((String n) => !providedUpstream.contains(n))
      .toSet();
  final Set<String> instNames =
      instances.map((ServiceInstance i) => i.type.toString()).toSet();

  final List<String> notInRegistry =
      instNames.where((String n) => !regNames.contains(n)).toList();
  final List<String> notChecked =
      regNames.where((String n) => !instNames.contains(n)).toList();
  if (notInRegistry.isNotEmpty || notChecked.isNotEmpty) {
    throw ArgumentError(
        '装配清单与启动期校验实例不一致：'
        '${notInRegistry.isEmpty ? '' : 'instances 有类型未在 registry 登记：$notInRegistry；'}'
        '${notChecked.isEmpty ? '' : 'registry 有类型未被校验覆盖：$notChecked；'}'
        '两者应由 registryInstances(registry, locator) 同一张表派生。');
  }
}
