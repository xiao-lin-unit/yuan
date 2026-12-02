import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/data · 业务展示族
/// 【实现功能】所有展示件的**唯一表面源**：中性卡片底 + 统一圆角，取色只从 ColorScheme 角色色计算。卡片 / 列表项默认无描边，仅字段类容器可显式开启 0.5dp 发丝线。
/// 【使用限制】组件库内禁止再写 BoxDecoration / Color(0x...) / 硬编码圆角；换主题或明暗由同一 ColorScheme 自动重算，不判断 isDark。`border: true` 只留给输入框、禁用槽这类「需要轮廓提示可交互」的场景，不要给卡片 / 列表项开。
/// 【入参与结果】`AppSurface.card(context, {color, radius, border})` / `.tile(context, {color, radius, border})` 返回 BoxDecoration；color 为空取 surfaceContainerLow，radius 为空取 AppRadiusSpec.surfaceCard（tile 为 sm），border 默认 false。
/// 【异常与调用方处理】不抛异常；调用方需自行保证在 MaterialApp 之下调用（Theme.of(context) 需要有效 Theme）。
class AppSurface {
  const AppSurface._();

  /// 卡片表面。`border` 默认 **false**：卡片靠底色与留白分层，不画框。
  static BoxDecoration card(
    BuildContext context, {
    Color? color,
    double? radius,
    bool border = false,
  }) {
    final ColorScheme cs = AppColorSpec.global(context);
    return BoxDecoration(
      color: color ?? cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius ?? AppRadiusSpec.surfaceCard),
      border: border
          ? Border.all(color: cs.outlineVariant, width: AppBorderSpec.hairline)
          : null,
    );
  }

  /// 列表项 / 小容器表面。与 [card] 同一套口径，默认同样无描边。
  static BoxDecoration tile(
    BuildContext context, {
    Color? color,
    double? radius,
    bool border = false,
  }) =>
      card(
        context,
        color: color,
        radius: radius ?? AppRadiusSpec.surfaceTile,
        border: border,
      );

  /// 小徽章底：选中/计数/状态标签统一用 surfaceContainerHighest，无彩色渐变、无描边。
  static BoxDecoration badge(BuildContext context, {Color? color}) {
    final ColorScheme cs = AppColorSpec.global(context);
    return BoxDecoration(
      color: color ?? cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceBadge),
    );
  }
}
