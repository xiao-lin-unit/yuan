import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/data · 业务展示族
/// 【实现功能】通用列表行：可选拖柄 / 前导 / 标题 / 副标题 / 尾随数值 / 徽章 / 点击，统一 48dp 触控区与中性卡面。
/// 【使用限制】不持有业务值；拖柄只在 dragIndex 非空时渲染（交给外层 ReorderableListView）；尾随数值由调用方格式化好后传入；尾随数值与徽章在右侧**纵向堆叠**，不参与横向竞争。
/// 【入参与结果】`AppRowTile({title, subtitle, leading, trailing, badge, onTap, dragIndex, tone})`；`AppValueBadge(text, {color})` 为小徽章。
/// 【异常与调用方处理】不抛异常；onTap / dragIndex 对应的回调与列表由调用方保证有效，onTap 内异常自行处理。
class AppValueBadge extends StatelessWidget {
  const AppValueBadge(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Container(
      decoration: AppSurface.badge(context),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapXs,
        vertical: AppSpacingSpec.gapXxs,
      ),
      child: Text(
        text,
        // 徽章拿到的宽度由外层右侧列约束；过长时省略而不是撑破 Row。
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color ?? cs.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 通用列表行。
///
/// 【横向溢出修复】旧实现把 trailing / badge 都放在同一个 Row 的**非 flex
/// 子节点**里：Row 会先用 unbounded 横向约束量出它们各自的固有宽度，再把
/// 剩余宽度交给中间 Expanded。窄屏或「可用额度 ¥…」+「还款日每月 N 日」
/// 同时出现时，两段固有宽度相加就超过可用宽度，RenderFlex 右侧溢出。
///
/// 现在两者收进右侧一个 `Expanded(flex: 2)` 列，中间文字用
/// `Expanded(flex: 3)`：Row 先扣掉拖柄 / 前导 / 间距，再把剩余按 3:2 分给
/// 两个 flex 子节点，任何一侧都不会拿到 unbounded 宽度，因此不会再溢出。
/// 尾随数值用 FittedBox.scaleDown 保持单行，徽章用 ellipsis 兜底。
class AppRowTile extends StatelessWidget {
  const AppRowTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.badge,
    this.onTap,
    this.dragIndex,
    this.tone,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final Widget? badge;
  final VoidCallback? onTap;
  final int? dragIndex;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    final bool hasRight = trailing != null || badge != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
          child: Semantics(
            button: onTap != null,
            label: title,
            child: Container(
              decoration: AppSurface.tile(context),
              constraints:
                  const BoxConstraints(minHeight: AppSpacingSpec.touchTarget),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingSpec.gapMd,
                vertical: AppSpacingSpec.gapSm,
              ),
              child: Row(
                children: <Widget>[
                  if (dragIndex != null)
                    ReorderableDragStartListener(
                      index: dragIndex!,
                      child: Padding(
                        padding: const EdgeInsets.only(right: AppSpacingSpec.gapXs),
                        child: Icon(
                          Icons.drag_indicator,
                          size: AppIconSize.md,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (leading != null) ...<Widget>[
                    leading!,
                    const SizedBox(width: AppSpacingSpec.gapSm),
                  ],
                  // 中间文字：flex 子节点，宽度由 Row 分配，标题单行省略。
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (subtitle != null) ...<Widget>[
                          const SizedBox(height: AppSpacingSpec.gapXxs),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (hasRight) ...<Widget>[
                    const SizedBox(width: AppSpacingSpec.gapXs),
                    // 右侧列同样是 flex 子节点：金额在上、徽章在下，
                    // 不再各自拿 unbounded 宽度去和中间文字抢横向空间。
                    Expanded(
                      flex: 2,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (trailing != null)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: DefaultTextStyle(
                                style: theme.textTheme.titleMedium!.copyWith(
                                  color: tone ?? cs.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.right,
                                child: trailing!,
                              ),
                            ),
                          if (badge != null) ...<Widget>[
                            const SizedBox(height: AppSpacingSpec.gapXxs),
                            Align(
                              alignment: Alignment.centerRight,
                              child: badge!,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
