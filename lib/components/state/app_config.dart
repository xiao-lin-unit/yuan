import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../contracts/app_control_base.dart';
import '../tokens/app_metrics.dart';

/// 【所属模块】components/state · 全局元组件（配置）
/// 【实现功能】对应 Ant Design ConfigProvider，统一管理 locale、默认尺寸、波纹、减少动效、文本缩放、一键禁用与方向；所有组件禁止自行决定这些默认值。
/// 【使用限制】规范要求必须在 MaterialApp 之上用 ChangeNotifierProvider 注入；本并存实现未注入时 `of/watch` 自动回退到默认常量，保证组件库可独立使用，但此时 `update()` 不生效。
/// 【入参与结果】构造收 7 个命名参数；`of(context)` 不订阅、`watch(context)` 订阅变化；`update({...})` 只在值变化时 notifyListeners；`textScaleFactor` 由调用方自行按 AppTypeScale.maxTextScale 夹取。
/// 【异常与调用方处理】`of/watch` 捕获 ProviderNotFoundException 并返回内置默认值，不抛异常；调用方需自行在正式接入时注入实例，否则动态改配置不会刷新界面。
class AppConfig extends ChangeNotifier {
  AppConfig({
    this.locale = const Locale('zh', 'CN'),
    this.defaultSize = AppControlSize.standard,
    this.waveEnabled = true,
    this.reduceMotion = false,
    this.textScaleFactor = 1.0,
    this.componentDisabled = false,
    this.direction = TextDirection.ltr,
  });

  Locale locale;
  AppControlSize defaultSize;
  bool waveEnabled;
  bool reduceMotion;
  double textScaleFactor;
  bool componentDisabled;
  TextDirection direction;

  bool get motionEnabled => !reduceMotion;

  static final AppConfig _fallback = AppConfig();

  static AppConfig of(BuildContext context) {
    try {
      return Provider.of<AppConfig>(context, listen: false);
    } on Object {
      return _fallback;
    }
  }

  static AppConfig watch(BuildContext context) {
    try {
      return context.watch<AppConfig>();
    } on Object {
      return _fallback;
    }
  }

  void update({
    Locale? locale,
    AppControlSize? defaultSize,
    bool? waveEnabled,
    bool? reduceMotion,
    double? textScaleFactor,
    bool? componentDisabled,
    TextDirection? direction,
  }) {
    var changed = false;
    if (locale != null && locale != this.locale) {
      this.locale = locale!; changed = true;
    }
    if (defaultSize != null && defaultSize != this.defaultSize) {
      this.defaultSize = defaultSize!; changed = true;
    }
    if (waveEnabled != null && waveEnabled != this.waveEnabled) {
      this.waveEnabled = waveEnabled!; changed = true;
    }
    if (reduceMotion != null && reduceMotion != this.reduceMotion) {
      this.reduceMotion = reduceMotion!; changed = true;
    }
    if (textScaleFactor != null && textScaleFactor != this.textScaleFactor) {
      this.textScaleFactor = textScaleFactor!; changed = true;
    }
    if (componentDisabled != null && componentDisabled != this.componentDisabled) {
      this.componentDisabled = componentDisabled!; changed = true;
    }
    if (direction != null && direction != this.direction) {
      this.direction = direction!; changed = true;
    }
    if (changed) notifyListeners();
  }
}
