part of '../entry_screen.dart';

/// 日记录：按连续日期倒序的卡片列表（原型「12.23 今天 / 支:¥0」）。
///
/// 没有记录的日期也照样显示一张 0 卡；点卡展开当日逐笔明细，
/// 每条可删除（真撤销），待报销支出可销账。日期归属按 occurred_at。
class FlowDayGroups extends StatefulWidget {
  const FlowDayGroups({
    super.key,
    required this.days,
    required this.onDelete,
    required this.onSettle,
  });

  final List<FlowDayGroup> days;
  final Future<void> Function(FlowRecord record) onDelete;
  final Future<void> Function(FlowRecord record) onSettle;

  @override
  State<FlowDayGroups> createState() => _FlowDayGroupsState();
}

class _FlowDayGroupsState extends State<FlowDayGroups> {
  final Set<int> _expanded = <int>{};

  void _toggle(int key) => setState(() {
        if (!_expanded.remove(key)) _expanded.add(key);
      });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final FlowDayGroup group in widget.days)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapSm),
              child: _FlowDayCard(
                group: group,
                expanded: _expanded.contains(group.date.millisecondsSinceEpoch),
                onToggle: () => _toggle(group.date.millisecondsSinceEpoch),
                onDelete: widget.onDelete,
                onSettle: widget.onSettle,
              ),
            ),
        ],
      ),
    );
  }
}

class _FlowDayCard extends StatelessWidget {
  const _FlowDayCard({
    required this.group,
    required this.expanded,
    required this.onToggle,
    required this.onDelete,
    required this.onSettle,
  });

  final FlowDayGroup group;
  final bool expanded;
  final VoidCallback onToggle;
  final Future<void> Function(FlowRecord record) onDelete;
  final Future<void> Function(FlowRecord record) onSettle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    return Container(
      decoration: AppSurface.card(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      flowDayLabel(group.date),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '支: ${MoneyFormat.yuan0(group.expense)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.tokens.income,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapSm),
                  Text(
                    '收: ${MoneyFormat.yuan0(group.income)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.tokens.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...<Widget>[
            Divider(height: 1, color: cs.outlineVariant),
            if (group.records.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
                child: Text(
                  '这天没有记过一笔。',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              )
            else
              for (final FlowRecord r in group.records)
                _FlowRecordRow(
                  record: r,
                  onDelete: () => unawaited(onDelete(r)),
                  onSettle: () => unawaited(onSettle(r)),
                ),
          ],
        ],
      ),
    );
  }
}

/// 当日逐笔：分类编号 / 对手方 / 备注 + 金额 + 删除；待报销支出可销账。
class _FlowRecordRow extends StatelessWidget {
  const _FlowRecordRow({
    required this.record,
    required this.onDelete,
    required this.onSettle,
  });

  final FlowRecord record;
  final VoidCallback onDelete;
  final VoidCallback onSettle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final cs = AppColorSpec.global(context);
    final String title = record.note.isNotEmpty
        ? record.note
        : (record.counterparty.isNotEmpty ? record.counterparty : '记一笔');
    final String subtitle = <String>[
      record.kind.label,
      '分类 ${record.categoryId}',
      if (record.isCreditSpend) '信用卡消费·不计当天',
      if (record.reimburseState == FlowReimburseState.pending) '待报销',
      if (record.reimburseState == FlowReimburseState.settled) '已报销',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapMd,
        vertical: AppSpacingSpec.gapXs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(title, style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpacingSpec.gapXxs),
                Text(
                  subtitle,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Text(
            MoneyFormat.yuan(record.amount),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: record.kind == FlowKind.expense
                  ? cs.onSurface
                  : context.tokens.income,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (record.reimburseState == FlowReimburseState.pending)
            IconButton(
              icon: const Icon(AppIcons.accountAdd),
              tooltip: '报销到账销账',
              onPressed: onSettle,
            ),
          IconButton(
            icon: const Icon(AppIcons.trash),
            tooltip: '删除这一笔',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

/// 日期标签：今天 / 昨天 / 前天 / MM.DD（与原型一致）。
String flowDayLabel(DateTime date) {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int diff = today.difference(date).inDays;
  final String md =
      '${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  return switch (diff) {
    0 => '$md 今天',
    1 => '$md 昨天',
    2 => '$md 前天',
    _ => md,
  };
}
