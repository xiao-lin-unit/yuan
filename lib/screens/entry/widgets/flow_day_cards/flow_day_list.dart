part of '../flow_day_cards.dart';

/// 日记录整个列表：每一日的支出 / 收入作为一项，一项 = 一张 [FlowDayCard]。
/// 窗口恒为「当月 1 日 ~ 今天」的连续日期倒序，由
/// [FlowQueryFacade.homeSnapshot] 生成（含无记录的空日），之前的记录不展示；
/// 本组件只按顺序铺开，不筛日期、不补空日、不算合计。
/// 【所属模块】screens/entry/widgets · 日记录卡
/// 【实现功能】把单侧 FlowDayGroup 列表渲染成日卡片列表。
/// 【使用限制】纯展示；名称映射与写动作回调均由页面传入。
/// 【入参与结果】收 days / categoryNames / accountNames / onDelete / onSettle；返回 StatelessWidget。
/// 【异常与调用方处理】不抛异常；空列表返回空 Column，空态由页面负责。
class FlowDayList extends StatelessWidget {
  const FlowDayList({
    super.key,
    required this.days,
    required this.categoryNames,
    required this.accountNames,
    required this.onDelete,
    required this.onSettle,
  });

  final List<FlowDayGroup> days;
  final Map<int, String> categoryNames;
  final Map<int, String> accountNames;
  final void Function(FlowRecord record) onDelete;
  final void Function(FlowRecord record) onSettle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final FlowDayGroup group in days)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapSm),
                child: FlowDayCard(
                  group: group,
                  categoryNames: categoryNames,
                  accountNames: accountNames,
                  onDelete: onDelete,
                  onSettle: onSettle,
                ),
              ),
          ],
        ),
      );
}
