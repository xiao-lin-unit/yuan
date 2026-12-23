part of '../entry_screen.dart';

const List<String> _kWeekLabels = <String>[
  '周一', '周二', '周三', '周四', '周五', '周六', '周日',
];

/// 周记录：本周一~周日 7 格数值 + 柱形 + 周几标签，支出 / 收入各一张。
///
/// 只画不算：7 个值与总计都由 [FlowQueryFacade.homeSnapshot] 单侧生成；
/// 信用卡消费不计支出当天（F9-b），报销冲减不计收入（F10-a）。
class FlowWeekChart extends StatelessWidget {
  const FlowWeekChart({
    super.key,
    required this.kind,
    required this.values,
    required this.total,
  });

  final FlowKind kind;
  final List<double> values;
  final double total;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    final double max = values.fold<double>(
      0,
      (double a, double b) => b > a ? b : a,
    );
    final Color barColor = kind == FlowKind.expense
        ? context.tokens.expense
        : context.tokens.income;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: Container(
        decoration: AppSurface.card(context),
        padding: const EdgeInsets.all(AppSpacingSpec.gapSection),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              kind == FlowKind.expense ? '本周支出' : '本周收入',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacingSpec.gapSm),
            Text(
              '总计: ${MoneyFormat.yuan(total)}',
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacingSpec.gapXl),
            SizedBox(
              height: AppSpacingSpec.gapSection * 5,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: _FlowWeekColumn(
                        label: _kWeekLabels[i],
                        value: i < values.length ? values[i] : 0,
                        max: max,
                        color: barColor,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 周记录的一格：上方数值、中段柱形、下方周几。
class _FlowWeekColumn extends StatelessWidget {
  const _FlowWeekColumn({
    required this.label,
    required this.value,
    required this.max,
    required this.color,
  });

  final String label;
  final double value;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    // 柱高按当周最大格等比缩放；全为 0 时不画柱，只留数值与标签。
    final double fraction = max <= 0 ? 0 : value / max;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value.toStringAsFixed(2),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacingSpec.gapXs),
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: fraction <= 0 ? 0 : fraction,
              widthFactor: 0.42,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(AppRadiusSpec.small),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacingSpec.gapXs),
        Text(
          label,
          maxLines: 1,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}
