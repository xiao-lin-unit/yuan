/// 【所属模块】styles/spec · 样式规格层（统一入口）
/// 【实现功能】把全软件样式按**维度拆分、按位置分类**收进同一目录：
///   · `app_color_spec.dart`    颜色：全局 / 语义 / 固定 / 特殊位置 / 组件 五组；
///   · `app_border_spec.dart`   边框：宽度档 + 线条工厂（显隐由组件自己定）；
///   · `app_spacing_spec.dart`  留白：按组件语义的上下左右 EdgeInsets + gap；
///   · `app_radius_spec.dart`   圆角：项目微调档与组件库规范档分别登记。
/// 【使用限制】本目录是**配置与消费入口**，不是第二套数值源：
///   线宽数值只在 `AppStroke` 定义一次，间距数值只在 `kit.AppSpacing`
///   定义一次，颜色只从 `ColorScheme` / `AppThemeTokens` / 既有色表取。
///   组件从这里取配置，不在 build 里写魔法数、不自己拼 lerp。
///   边框**显隐**由组件自己控制（`border: null` 或传 outline 工厂），
///   本层不提供 visible 开关。
/// 【入参与结果】统一 `import 'package:yuan/styles/spec/app_spec.dart';`，
///   四个类 `AppColorSpec` / `AppBorderSpec` / `AppSpacingSpec` / `AppRadiusSpec`
///   全部为静态入口，无状态、无副作用。
/// 【异常与调用方处理】不抛异常；颜色类入口需要有效 Theme（MaterialApp 之下），
///   未注册 `AppThemeTokens` 扩展时会现场派生兜底。新增接口按项目规范
///   硬-20 写全五标签注释。

export 'app_border_spec.dart';
export 'app_color_spec.dart';
export 'app_radius_spec.dart';
export 'app_spacing_spec.dart';
