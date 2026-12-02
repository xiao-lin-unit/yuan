import 'package:material_ui/material_ui.dart';
import '../tokens/app_metrics.dart';
import '../tokens/app_spacing.dart';
import 'app_surface.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】快筛标签：前导图标 + 文案 + 计数，选中用 primaryContainer，无渐变无阴影。
/// 【使用限制】受控：selected 与 onSelected 由调用方持有；组件不保存状态；文案与计数由调用方拼好传入。
/// 【入参与结果】`AppFilterChip({icon, label, count, selected, onSelected})` 返回 Widget；count 为 null 时只显示 label。
/// 【异常与调用方处理】不抛异常；onSelected 内异常由调用方自行处理。
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    this.icon,
    required this.label,
    this.count,
    required this.selected,
    required this.onSelected,
  });

  final IconData? icon;
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final Color bg = selected ? cs.primaryContainer : cs.surfaceContainerLow;
    final Color fg = selected ? cs.onPrimaryContainer : cs.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: count == null ? label : '$label $count',
      child: GestureDetector(
        onTap: onSelected,
        child: Container(
          height: AppSpacing.controlHeightCompact,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant,
              width: AppBorder.width,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon!, size: AppIconSize.sm, color: fg),
                const SizedBox(width: AppSpacing.s1),
              ],
              Text(
                count == null ? label : '$label $count',
                style: theme.textTheme.labelMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
