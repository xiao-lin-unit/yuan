import 'package:material_ui/material_ui.dart';

/// 全软件**唯一**的「划分性描边」真源。
///
/// 旧版做法是 `cs.outlineVariant` 实色 + 0.5 不透明度 + 1dp：
/// - 亮色下 outlineVariant 是中灰，线明显比卡片深 → 「颜色又很暗」；
/// - 暗色下它比容器还深，叠 0.5 alpha 后变成一条深沟 → 「区域界限太明显」；
/// - 1dp 在高分屏上等于 2~3 物理像素 → 「偏粗」。
///
/// 现在改为：**往背景里掺一点 onSurface 的中性色**。
/// 亮色得到极浅灰线（不暗），暗色得到略亮的线（不是深沟），
/// 两端都与容器底色同族，对比度天然低；再配 [AppStroke.width] 的
/// 0.5dp 发丝线，划分感只剩「轻轻一道」。
///
/// 所有容器描边、分隔线、选项容器、图片占位框都从这里取色，
/// 改一处即可整体调节，禁止组件里再写 `cs.outline` / `cs.outlineVariant`
/// / `cs.onSurfaceVariant` 当边框色。
///
/// 【分层】本文件是**线宽 / 线色的唯一数值真源**；组件不该直接调它，
/// 统一从 `styles/spec/app_border_spec.dart` 的 `AppBorderSpec` 取工厂。
/// 规格层只桥接不复制数字，所以改这里一处、全软件同步。
/// **是否显示边框不由本层决定**：见 `AppDecorations` / `AppSurface` 的
/// `border` 逃生口，显隐归具体组件自己控制。
///
/// 【本轮：全项目边框收细】这里是**唯一的线宽真源**：
/// `AppBorder.thin` / `AppBorder.focused` 都桥接到下面两个常量，
/// 组件库 `kit.AppBorder.width` / `widthFocused` 按同一档取值。
/// 卡片与列表项的边框已整体去掉（见 AppDecorations / AppSurface），
/// 保留下来的输入框、弹层、选中环、分隔线统一按这一档走。
abstract final class AppStroke {
  AppStroke._();

  /// 常规划分线宽：0.5dp（2x 屏 ≈1 物理像素）。
  /// 由 0.6 再收一档，配合「卡片/列表项无描边」，整屏不再有框感。
  static const double width = 0.5;

  /// 需要明确可见的强调线（选中 / 聚焦 / 角标）：1dp。
  /// 由 1.5 收细，仍能与 0.5dp 常规线拉开层次。
  static const double emphasisWidth = 1.0;

  /// 中性色掺入比例：亮色 10% 黑、暗色 14% 白。
  static double _mix(ColorScheme cs) =>
      cs.brightness == Brightness.dark ? 0.14 : 0.10;

  /// 实色（不带 alpha），因为很多调用方会再叠一次
  /// `withValues(alpha: AppOpacity.outline)`，这里再带 alpha 会二次衰减。
  static Color colorFor(ColorScheme cs) =>
      Color.lerp(cs.surface, cs.onSurface, _mix(cs)) ?? cs.outlineVariant;

  static Color color(BuildContext context) =>
      colorFor(Theme.of(context).colorScheme);

  static BorderSide sideFor(ColorScheme cs) =>
      BorderSide(color: colorFor(cs), width: width);

  static BorderSide side(BuildContext context) =>
      sideFor(Theme.of(context).colorScheme);

  static Border allFor(ColorScheme cs) =>
      Border.all(color: colorFor(cs), width: width);

  static Border all(BuildContext context) =>
      allFor(Theme.of(context).colorScheme);
}
