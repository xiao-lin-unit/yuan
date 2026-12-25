part of '../entry_screen.dart';

/// 顶部风景摘要卡：按当前分段展示「月支出 / 月收入」主数字与本月结余。
///
/// 与资债页 `_heroFor` 同一手法：tab 只换标签 / 主次 / 数字，不新增口径；
/// 两侧金额始终来自同一份 [FlowMonthSummary]，不混算、不相加。
/// 三个数字（主数字 / 次数字 / 本月结余）都是**当月 1 日 ~ 今天已生成**
/// 的记录，与下方日记录同一窗口，不是最近 30 天的滚动合计。
/// 样式全部走全局令牌与 AppSceneryFrame 的局部 Theme，页面不写死颜色。
class FlowHero extends StatelessWidget {
  const FlowHero({super.key, required this.month, required this.kind});

  final FlowMonthSummary month;
  final FlowKind kind;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    final bool expense = kind == FlowKind.expense;
    final String mainLabel = expense ? '月支出' : '月收入';
    final double mainValue = expense ? month.expense : month.income;
    final String sideLabel = expense ? '月收入' : '月支出';
    final double sideValue = expense ? month.income : month.expense;
    return Container(
      decoration: AppSurface.card(context),
      padding: const EdgeInsets.all(AppSpacingSpec.gapSection),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            mainLabel,
            style: theme.textTheme.labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            MoneyFormat.yuan0(mainValue),
            style: theme.textTheme.displaySmall?.copyWith(
              color: context.tokens.income,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapMd),
          Text(
            sideLabel,
            style: theme.textTheme.labelMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            MoneyFormat.yuan0(sideValue),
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
