part of '../entry_screen.dart';

/// 顶部风景摘要卡：月支出 / 月收入 / 本月结余。
///
/// 样式全部走全局令牌与 AppSceneryFrame 的局部 Theme（卡面透明、
/// 白字），页面不写死颜色与圆角。金额由调用方算好传入（元）。
class FlowHero extends StatelessWidget {
  const FlowHero({super.key, required this.month});

  final FlowMonthSummary month;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    return Container(
      decoration: AppSurface.card(context),
      padding: const EdgeInsets.all(AppSpacingSpec.gapSection),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '月支出',
            style: theme.textTheme.labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            MoneyFormat.yuan0(month.expense),
            style: theme.textTheme.displaySmall?.copyWith(
              color: context.tokens.income,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapMd),
          Text(
            '月收入',
            style: theme.textTheme.labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            MoneyFormat.yuan0(month.income),
            style: theme.textTheme.titleLarge?.copyWith(
              color: context.tokens.expense,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapMd),
          Align(
            alignment: Alignment.centerRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '本月结余',
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: AppSpacingSpec.gapXxs),
                Text(
                  MoneyFormat.yuan0(month.balance),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
