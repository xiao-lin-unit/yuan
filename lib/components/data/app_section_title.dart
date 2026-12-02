import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/data · 业务展示族
/// 【实现功能】分区标题：左对齐标签 + 可选说明 + 可选右侧动作，统一 8 点网格留白与字阶。
/// 【使用限制】只读展示，不持有状态；标题文案由调用方给（组件内不拼中文）；不画装饰线、不写彩色。
/// 【入参与结果】`AppSectionTitle(label, {hint, trailing, actionLabel, onAction})` 返回 Widget；onAction 为空时不渲染动作。
/// 【异常与调用方处理】不抛异常；onAction 回调里的异常由调用方自行 try/catch。
class AppSectionTitle extends StatelessWidget {
  const AppSectionTitle(
    this.label, {
    super.key,
    this.hint,
    this.trailing,
    this.actionLabel,
    this.onAction,
  });

  final String label;
  final String? hint;
  final Widget? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacingSpec.pageInset,
        AppSpacingSpec.gapMd,
        AppSpacingSpec.pageInset,
        AppSpacingSpec.gapXs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (hint != null) ...<Widget>[
                  const SizedBox(height: AppSpacingSpec.gapXxs),
                  Text(
                    hint!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(width: AppSpacingSpec.gapXxs),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSpacingSpec.touchTarget,
                  AppSpacingSpec.touchTarget,
                ),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
