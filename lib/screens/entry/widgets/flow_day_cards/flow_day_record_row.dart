part of '../flow_day_cards.dart';

/// 日卡片里的一笔记录：小圆点 + 分类名，右侧带符号金额与账户名。
/// 金额符号一律走 [MoneyFormat.signed]，方向由 kind 推导，不自己拼 '¥'。
/// 【所属模块】screens/entry/widgets · 日记录卡
/// 【实现功能】展示一笔单据的分类、金额、付款/入账账户与删除 / 销账入口。
/// 【使用限制】只读展示；不读库；信用卡消费与报销冲减单在副标题标注，不改金额。
/// 【入参与结果】收 record / categoryName / accountName / onDelete / onSettle；返回 StatelessWidget。
/// 【异常与调用方处理】不抛异常；回调由页面走唯一写入口。
class FlowDayRecordRow extends StatelessWidget {
  const FlowDayRecordRow({
    super.key,
    required this.record,
    required this.categoryName,
    required this.accountName,
    required this.onDelete,
    required this.onSettle,
  });

  final FlowRecord record;
  final String categoryName;
  final String accountName;
  final VoidCallback onDelete;
  final VoidCallback onSettle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    final bool expense = record.kind == FlowKind.expense;
    final AccountDirection direction =
        expense ? AccountDirection.outbound : AccountDirection.inbound;
    final String subtitle = <String>[
      accountName,
      if (record.isCreditSpend) '信用卡消费·不计当天',
      if (record.reimburseOf != null) '报销冲减·不计收入',
      if (record.reimburseState == FlowReimburseState.pending) '待报销',
      if (record.reimburseState == FlowReimburseState.settled) '已报销',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapMd,
        vertical: AppSpacingSpec.gapXs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacingSpec.gapXs),
            child: Container(
              width: AppSpacingSpec.gapXs,
              height: AppSpacingSpec.gapXs,
              decoration: BoxDecoration(
                color: expense ? context.tokens.expense : context.tokens.income,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: AppSpacingSpec.gapSm),
          Expanded(
            child: Text(categoryName, style: theme.textTheme.bodyLarge),
          ),
          const SizedBox(width: AppSpacingSpec.gapSm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                MoneyFormat.signed(direction, record.amount),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: expense ? context.tokens.expense : context.tokens.income,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacingSpec.gapXxs),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          // 删除 / 销账入口跟在行尾，不折叠进二级弹层。
          if (record.reimburseState == FlowReimburseState.pending)
            IconButton(
              icon: const Icon(AppIcons.accountAdd),
              visualDensity: VisualDensity.compact,
              tooltip: '报销到账销账',
              onPressed: onSettle,
            ),
          IconButton(
            icon: const Icon(AppIcons.trash),
            visualDensity: VisualDensity.compact,
            tooltip: '删除这一笔',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
