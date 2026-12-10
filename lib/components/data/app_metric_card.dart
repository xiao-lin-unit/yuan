import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】大数字主卡（Hero）：标签 / 主数值 / 口径说明 / 补充明细 / 一行指标条，全部中性表面。
/// 【使用限制】受控：value 与 metrics 由调用方算好传入，组件不读数据库、不格式化金额；accent 为空时走 onSurface，只允许传 ColorScheme 角色色。
/// 【入参与结果】`AppMetricCard({label, value, caption, detail, accent, metrics})`；`AppMetricItem(label, value)` 为指标条元素；`AppMetricStrip(items)` 可单独复用。
/// 【异常与调用方处理】不抛异常；metrics 为空时不渲染指标条，调用方需自行保证 value 已格式化且不为 null 空串。
class AppMetricItem {
  const AppMetricItem(this.label, this.value);
  final String label;
  final String value;
}

class AppMetricStrip extends StatelessWidget {
  const AppMetricStrip(this.items, {super.key});
  final List<AppMetricItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Row(
      children: <Widget>[
        for (int i = 0; i < items.length; i++) ...<Widget>[
          if (i > 0)
            Container(
              width: AppBorderSpec.hairline,
              height: AppSpacingSpec.gapLg,
              color: cs.outlineVariant,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  items[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacingSpec.gapXxs),
                Text(
                  items[i].value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class AppMetricCard extends StatelessWidget {
  const AppMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.detail,
    this.accent,
    this.metrics = const <AppMetricItem>[],
  });

  final String label;
  final String value;
  final String? caption;
  final String? detail;
  final Color? accent;
  final List<AppMetricItem> metrics;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Container(
      width: double.infinity,
      decoration: AppSurface.card(context),
      padding: const EdgeInsets.all(AppSpacingSpec.gapSection),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacingSpec.gapXs),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.displaySmall?.copyWith(
              color: accent ?? cs.onSurface,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          if (caption != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXs),
            Text(
              caption!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (detail != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXxs),
            Text(
              detail!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (metrics.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapSection),
            AppMetricStrip(metrics),
          ],
        ],
      ),
    );
  }
}
