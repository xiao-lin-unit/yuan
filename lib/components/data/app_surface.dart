import 'package:material_ui/material_ui.dart';
import '../tokens/app_metrics.dart';
import '../tokens/app_spacing.dart';

/// 【所属模块】components/data · 业务展示族
/// 【实现功能】所有展示件的**唯一表面源**：中性卡片底 + 发丝描边 + 统一圆角，取色只从 ColorScheme 角色色计算。
/// 【使用限制】组件库内禁止再写 BoxDecoration / Color(0x...) / 硬编码圆角；换主题或明暗由同一 ColorScheme 自动重算，不判断 isDark。
/// 【入参与结果】`AppSurface.card(context, {color, radius, border})` / `.tile(...)` 返回 BoxDecoration；color 为空取 surfaceContainerLow，radius 为空取 AppRadius.md。
/// 【异常与调用方处理】不抛异常；调用方需自行保证在 MaterialApp 之下调用（Theme.of(context) 需要有效 Theme）。
class AppSurface {
  const AppSurface._();

  static BoxDecoration card(
    BuildContext context, {
    Color? color,
    double? radius,
    bool border = true,
  }) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: color ?? cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius ?? AppRadius.md),
      border: border
          ? Border.all(color: cs.outlineVariant, width: AppBorder.width)
          : null,
    );
  }

  static BoxDecoration tile(
    BuildContext context, {
    Color? color,
    double? radius,
  }) =>
      card(context, color: color, radius: radius ?? AppRadius.sm);

  /// 小徽章底：选中/计数/状态标签统一用 surfaceContainerHighest，无彩色渐变。
  static BoxDecoration badge(BuildContext context, {Color? color}) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: color ?? cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AppRadius.xs),
    );
  }
}
