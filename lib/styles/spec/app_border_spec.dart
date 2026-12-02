import 'package:material_ui/material_ui.dart';

import 'package:yuan/styles/app_stroke.dart';
import 'package:yuan/components/tokens/app_metrics.dart' as kit;

/// 【所属模块】styles/spec · 边框规格（唯一对外消费入口）
/// 【实现功能】把「线宽 + 线条形状 + 线色」收成一张表：
///   宽度档 hairline / emphasis / progressStroke，工厂 side() / outline() /
///   focusedSide() / errorSide()，并保留 schemeSide() / schemeOutline() 供
///   需要 `outlineVariant` 角色色的位置使用。
/// 【统一配置标准】全软件线宽 / 线条的唯一消费入口；`AppStroke` 与
/// `components/tokens/AppBorder` 只在定义层出现，组件不得直接引用。
/// 【使用限制】⚠️ **本文件不提供「是否显示边框」的开关**。显隐完全由具体组件
///   自己决定：`border: null` 就是不画，`border: AppBorderSpec.outlineOf(cs)`
///   就是画。卡片 / 列表项默认无边框、只留 `border: true` 逃生口，正是这条
///   规则的落点（见 AppDecorations / AppSurface）。
///   `AppStroke.width` 是底层唯一**数值**真源，本文件只桥接不另写数字；
///   `kit.AppBorder.width` 是组件库内部镜像，必须与它同档（验证脚本会查）。
/// 【入参与结果】所有工厂收 `ColorScheme`（或 `BuildContext`）并返回
///   `BorderSide` / `Border`；width 可覆盖，默认 hairline。
/// 【异常与调用方处理】不抛异常；调用方须自行决定显隐与传哪种线色。
///   把 `progressStroke` 误当边框宽度会把线画粗——它只给进度圈用。
abstract final class AppBorderSpec {
  const AppBorderSpec._();

  // ── 宽度档（桥接唯一数值真源，不另写数字） ───────────────────────
  /// 常规划分线 / 容器描边：0.5dp。
  static const double hairline = AppStroke.width;

  /// 聚焦 / 选中 / 错误这类需要辨识的线：1.0dp。
  static const double emphasis = AppStroke.emphasisWidth;

  /// 进度圈描边：2dp。**不是边框宽度**，只是以前误借了线宽令牌。
  static const double progressStroke = kit.AppBorder.progressStroke;

  // ── 线条工厂：只产「线」，不决定显隐 ────────────────────────────
  /// 中性划分线：往背景掺一点 onSurface，亮暗都不形成深沟。
  static BorderSide sideOf(
    ColorScheme cs, {
    Color? color,
    double? width,
  }) =>
      BorderSide(
        color: color ?? AppStroke.colorFor(cs),
        width: width ?? hairline,
      );

  /// 中性描边框（四边同线）。
  static Border outlineOf(
    ColorScheme cs, {
    Color? color,
    double? width,
  }) =>
      Border.all(
        color: color ?? AppStroke.colorFor(cs),
        width: width ?? hairline,
      );

  /// 角色色线：取 `outlineVariant`，用于弹层 / 输入框这类"这是浮层/能填"
  /// 的功能辨识线，与 AppDecorations / SheetPalette 的原有取色一致。
  static BorderSide schemeSideOf(ColorScheme cs, {double? width}) =>
      BorderSide(color: cs.outlineVariant, width: width ?? hairline);

  static Border schemeOutlineOf(ColorScheme cs, {double? width}) =>
      Border.all(color: cs.outlineVariant, width: width ?? hairline);

  /// 聚焦线：主色 + 强调档，保证与常规线拉开层次。
  static BorderSide focusedSideOf(ColorScheme cs) =>
      BorderSide(color: cs.primary, width: emphasis);

  /// 错误线：错误色 + 强调档。
  static BorderSide errorSideOf(ColorScheme cs) =>
      BorderSide(color: cs.error, width: emphasis);

  // ── context 便捷包装 ─────────────────────────────────────────────
  static BorderSide side(BuildContext context, {Color? color, double? width}) =>
      sideOf(Theme.of(context).colorScheme, color: color, width: width);

  static Border outline(BuildContext context, {Color? color, double? width}) =>
      outlineOf(Theme.of(context).colorScheme, color: color, width: width);

  static BorderSide schemeSide(BuildContext context, {double? width}) =>
      schemeSideOf(Theme.of(context).colorScheme, width: width);

  static Border schemeOutline(BuildContext context, {double? width}) =>
      schemeOutlineOf(Theme.of(context).colorScheme, width: width);
}
