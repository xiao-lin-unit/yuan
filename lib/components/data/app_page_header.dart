import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/data · 业务展示族
/// 【实现功能】页面级标题行：大标题 + 右上角动作区，替代各页手写的标题 + IconButton 组合。
/// 【使用限制】不建 AppBar、不建 Scaffold（项目 AppShell 是全局唯一 Scaffold）；动作按钮统一 48dp 触控区；标题只传文案。
/// 【入参与结果】`AppPageHeader(title, {subtitle, actions, padding})` 返回 Widget；actions 为空时只渲染标题。
/// 【异常与调用方处理】不抛异常；actions 内回调异常由调用方自行处理。
class AppPageHeader extends StatelessWidget {
  const AppPageHeader(
    this.title, {
    super.key,
    this.subtitle,
    this.actions,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacingSpec.pageInset,
      AppSpacingSpec.gapXs,
      AppSpacingSpec.pageInset,
      AppSpacingSpec.gapSm,
    ),
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: AppSpacingSpec.gapXxs),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          if (actions != null)
            for (final Widget a in actions!)
              SizedBox(
                width: AppSpacingSpec.touchTarget,
                height: AppSpacingSpec.touchTarget,
                child: Center(child: a),
              ),
        ],
      ),
    );
  }
}
