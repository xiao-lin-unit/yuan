import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】说明 / 提示卡：一张中性卡里列若干条「短标签 + 说明」，可带前导语义图标，去掉原来的 ⓘ 点开弹框与装饰线。
/// 【使用限制】只读；不持有状态、不弹浮层；说明文案由调用方给；color 为空时图标取 onSurfaceVariant。
/// 【入参与结果】`AppNoteItem(label, text, {icon})`；`AppNoteCard({title, items, icon, accent})` 返回 Widget，items 为空时不渲染。
/// 【异常与调用方处理】不抛异常；accent 需为 ColorScheme 角色色，调用方自行保证对比度。
class AppNoteItem {
  const AppNoteItem(this.label, this.text, {this.icon});
  final String label;
  final String text;
  final IconData? icon;
}

class AppNoteCard extends StatelessWidget {
  const AppNoteCard({
    super.key,
    this.title,
    required this.items,
    this.icon,
    this.accent,
  });

  final String? title;
  final List<AppNoteItem> items;
  final IconData? icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.pageInset),
      child: Container(
        width: double.infinity,
        decoration: AppSurface.card(context),
        padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (title != null) ...<Widget>[
              Text(
                title!,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacingSpec.gapSm),
            ],
            for (int i = 0; i < items.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: AppSpacingSpec.gapSm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (icon != null || items[i].icon != null)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacingSpec.gapXs),
                      child: Icon(
                        items[i].icon ?? icon!,
                        size: AppIconSize.sm,
                        color: accent ?? cs.onSurfaceVariant,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          items[i].label,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: cs.onSurface),
                        ),
                        const SizedBox(height: AppSpacingSpec.gapXxs),
                        Text(
                          items[i].text,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
