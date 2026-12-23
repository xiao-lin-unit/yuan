part of '../flow_day_cards.dart';

/// 日记录的一项 = 一张独立小卡片（原型「12.22 昨天 / 支:¥43.00」）。
///
/// 卡片头展示日期与该侧当日总额，下面**直接平铺**当日逐笔记录，
/// 不再折叠展开；每条行是 [FlowDayRecordRow] 小组件。
/// 数据全部由构造期传入，组件不读库、不算口径、不写颜色魔法数。
/// 【所属模块】screens/entry/widgets · 日记录卡
/// 【实现功能】渲染一个自然日的日期、支出/收入总额与当日逐笔记录。
/// 【使用限制】只读展示；名称映射由页面从分类 / 账户快照构造后传入；删除与销账回调上抛页面。
/// 【入参与结果】收 group / categoryNames / accountNames / onDelete / onSettle；返回 StatelessWidget。
/// 【异常与调用方处理】不抛异常；未知名回退为「未分类」/「（已删除的账户）」。
class FlowDayCard extends StatelessWidget {
  const FlowDayCard({
    super.key,
    required this.group,
    required this.categoryNames,
    required this.accountNames,
    required this.onDelete,
    required this.onSettle,
  });

  final FlowDayGroup group;

  /// category_id → 分类名（历史单据的分类被隐藏 / 软删后仍照旧展示）。
  final Map<int, String> categoryNames;

  /// account_id → 账户名（账户已删时界面提示，不改写单据）。
  final Map<int, String> accountNames;

  final void Function(FlowRecord record) onDelete;
  final void Function(FlowRecord record) onSettle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Container(
      decoration: AppSurface.card(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    flowDayLabel(group.date),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${group.totalLabel}: ${MoneyFormat.yuan(group.total)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (group.records.isEmpty)
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacingSpec.gapMd,
                right: AppSpacingSpec.gapMd,
                bottom: AppSpacingSpec.gapMd,
              ),
              child: Text(
                '这天没有记过一笔。',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final FlowRecord r in group.records)
                    FlowDayRecordRow(
                      record: r,
                      categoryName:
                          categoryNames[r.categoryId] ?? '未分类',
                      accountName:
                          accountNames[r.accountId] ?? '（已删除的账户）',
                      onDelete: () => onDelete(r),
                      onSettle: () => onSettle(r),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
