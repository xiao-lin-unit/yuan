import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/data/app_row_tile.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】可折叠分组标题：展开箭头 + 组名 + 数量徽章 + 组内合计，整行 48dp 可点。
/// 【使用限制】受控：collapsed 由调用方持有，组件内只有 AnimatedRotation 的视觉状态；不读取列表数据、不计算合计。
/// 【入参与结果】`AppGroupHeader({label, count, sumText, collapsed, onToggle})`；sumText 为空时不渲染合计。
/// 【异常与调用方处理】不抛异常；onToggle 内异常由调用方自行处理。
class AppGroupHeader extends StatelessWidget {
  const AppGroupHeader({
    super.key,
    required this.label,
    required this.count,
    this.sumText,
    required this.collapsed,
    required this.onToggle,
  });

  final String label;
  final int count;
  final String? sumText;
  final bool collapsed;
  final VoidCallback onToggle;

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
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
        child: Semantics(
          button: true,
          label: label,
          child: SizedBox(
            height: AppSpacingSpec.touchTarget,
            child: Row(
              children: <Widget>[
                AnimatedRotation(
                  turns: collapsed ? 0 : 0.5,
                  duration: AppMotion.mid,
                  child: Icon(Icons.expand_more,
                      size: AppIconSize.md, color: cs.onSurfaceVariant),
                ),
                const SizedBox(width: AppSpacingSpec.gapXs),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacingSpec.gapXs),
                AppValueBadge('$count'),
                if (sumText != null) ...<Widget>[
                  const SizedBox(width: AppSpacingSpec.gapSm),
                  Text(
                    sumText!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
