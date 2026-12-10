import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/layout/app_divider.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】分组菜单：一张中性卡里纵向排列若干行，行间只用 1dp 发丝线，48dp 触控区 + 尾随箭头。
/// 【使用限制】受控：条目由调用方构造，组件不拼路由、不读 context 之外的 Provider；onTap 为空的行纯展示且无箭头。
/// 【入参与结果】`AppMenuEntry({icon, title, subtitle, onTap, trailing})` 为数据项；`AppMenuGroup(entries)` 渲染整卡。
/// 【异常与调用方处理】不抛异常；条目 onTap 内异常由调用方自行 try/catch；entries 为空时渲染空卡（调用方应自行判断）。
class AppMenuEntry {
  const AppMenuEntry({
    required this.title,
    this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
  });
  final String title;
  final IconData? icon;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
}

class AppMenuGroup extends StatelessWidget {
  const AppMenuGroup(this.entries, {super.key});
  final List<AppMenuEntry> entries;

  @override
  Widget build(BuildContext context) {
    // final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.pageInset),
      child: Container(
        decoration: AppSurface.card(context),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < entries.length; i++) ...<Widget>[
              if (i > 0)
                AppDivider(
                  height: AppBorderSpec.hairline,
                  thickness: AppBorderSpec.hairline,
                  color: cs.outlineVariant,
                ),
              _MenuRow(entries[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.entry);
  final AppMenuEntry entry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return InkWell(
      onTap: entry.onTap,
      child: Semantics(
        button: entry.onTap != null,
        label: entry.title,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacingSpec.touchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacingSpec.gapMd,
            vertical: AppSpacingSpec.gapSm,
          ),
          child: Row(
            children: <Widget>[
              if (entry.icon != null) ...<Widget>[
                Icon(entry.icon!, size: AppIconSize.md, color: cs.onSurfaceVariant),
                const SizedBox(width: AppSpacingSpec.gapSm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(entry.title, style: theme.textTheme.bodyLarge),
                    if (entry.subtitle != null) ...<Widget>[
                      const SizedBox(height: AppSpacingSpec.gapXxs),
                      Text(
                        entry.subtitle!,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              if (entry.trailing != null)
                entry.trailing!
              else if (entry.onTap != null)
                Icon(Icons.chevron_right,
                    size: AppIconSize.md, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
