/// 【所属模块】styles/spec · 样式规格层（统一入口）
/// 【实现功能】把全软件样式按**维度拆分、按位置分类**收进同一目录：
///   · `app_color_spec.dart`    颜色：全局 / 语义 / 固定 / 特殊位置 / 组件 / 反馈浮层 六组；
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
///
/// ═══════════════ 统一配置标准（项目全局，硬约束） ═══════════════
/// 全软件所有组件（含业务页面、迁入件、组件库展示件）只从本目录取样式：
///   1. 颜色 ① 全局色唯一入口 `AppColorSpec.global(context)`；
///      ② 语义 / ③ 固定 / ④ 特殊位置 / ⑤ 组件 / ⑥ 反馈浮层按
///      `semantic / fixedIcon / special / component / feedback` 分类取，组件不自行拼
///      `Color.lerp` 或写 hex。**⑥ 反馈色必须底与字成对取**：只设 `backgroundColor`
///      而让文字继承 `snackBarTheme.contentTextStyle`（`onInverseSurface` 白字），
///      配浅色容器底就是「粉红底白字、看不清」。
///   2. 边框 线宽三档与线条工厂一律 `AppBorderSpec.*`；**显隐由组件自己控制**
///      （`border: null` 不画，传工厂即画），规格层不提供 visible 开关。
///   3. 留白 组件内边距取 `AppSpacingSpec.<组件名>`，间距取 `gap*`；
///      禁止 7/10/13/18/28 等魔法数，私有 `_k*Gap/Padding` 常量右值须桥接本层。
///   4. 圆角 一律 `AppRadiusSpec.*`（项目档 / 组件库规范档分别登记），
///      不再直接写 `AppRadius.*` 或 `kit.AppRadius.*`。
///   5. 例外（数值真源定义层，不消费配置）：`components/tokens/*`、
///      `styles/app_stroke.dart`、`styles/theme_tokens.dart`、`styles/color_math.dart`、
///      `lib/theme.dart`、`lib/settings.dart`（主题构建）、本目录自身、
///      `components/data/app_scenery.dart`（被本层反向引用，避免自循环）。
///      组件库基础原子件与上述例外之外的一切文件，一律按 1~4 取配置。

export 'package:yuan/styles/spec/app_border_spec.dart';
export 'package:yuan/styles/spec/app_color_spec.dart';
export 'package:yuan/styles/spec/app_radius_spec.dart';
export 'package:yuan/styles/spec/app_spacing_spec.dart';
