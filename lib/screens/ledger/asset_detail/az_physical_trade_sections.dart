import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart' show AppFilterChip;
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/database/ledger/az_entry_type.dart';

/// A7~A11 交易记录表名，五类共用。
/// 【所属模块】screens/ledger/asset_detail · A7~A11 共用
/// 【实现功能】作为详情页读取交易历史的唯一表名常量。
/// 【使用限制】只读常量；与 AzDb.az_asset_trade_record 同名。
/// 【入参与结果】无入参；返回 String。
/// 【异常与调用方处理】不抛异常。
const String kAzAssetTradeRecordTable = 'az_asset_trade_record';

String _kindCode(AzTradeKind kind) => switch (kind) {
      AzTradeKind.buy => 'buy',
      AzTradeKind.sell => 'sell',
      AzTradeKind.rent => 'rent',
      AzTradeKind.dividend => 'dividend',
    };

IconData _kindIcon(AzTradeKind kind) => switch (kind) {
      AzTradeKind.buy => AppIcons.add,
      AzTradeKind.sell => AppIcons.transfer,
      AzTradeKind.rent => AppIcons.giftMoney,
      AzTradeKind.dividend => AppIcons.giftMoney,
    };

/// 按 kind 把记录表的原始行收成归一化交易行；无买入记录时用次表金额补一条「新增录入」。
/// 【所属模块】screens/ledger/asset_detail · A7~A11 共用
/// 【实现功能】读共享账本中的交易记录表，倒序排列；历史资产没有买入记录时，取该类型次表的初始金额与资产起始日生成一条只读兜底行，不写库。
/// 【使用限制】纯内存派生；kinds 必须由类型策略给；兜底行只是展示，不生成账户流水。
/// 【入参与结果】收 ctx / 允许的动作 / 次表初始金额列名；返回 `List<AzTradeRow>`。
/// 【异常与调用方处理】不抛异常；缺次表或金额为 0 时不补兜底行。
///   兜底行来源标记为 [AzEntryType.opening]（期初事实），与真实交易动作区分。
List<AzTradeRow> azPhysicalTradeRows(
  AzAssetDetailContext ctx,
  List<AzTradeKind> kinds,
  String initialAmountColumn,
) {
  final List<AzTradeRow> rows = <AzTradeRow>[];
  for (final AzRecord r in ctx.data.rowsOf(kAzAssetTradeRecordTable)) {
    if (r.intOf('asset_id') != ctx.assetId) continue;
    final AzTradeKind? kind = switch (r.text('kind')) {
      'buy' => AzTradeKind.buy,
      'sell' => AzTradeKind.sell,
      'rent' => AzTradeKind.rent,
      _ => null,
    };
    if (kind == null || !kinds.contains(kind)) continue;
    final double amount = r.money('amount');
    final String label = ctx.policy?.tradeLabelOf(_kindCode(kind)) ??
        _kindCode(kind);
    final String note = r.text('note');
    final String period = r.text('period');
    // 出租行先给期间，再给备注；都没有才回落到「资金到账」。
    final String subtitle = <String>[
      if (period.isNotEmpty) period,
      if (note.isNotEmpty) note,
    ].join(' · ');
    rows.add(AzTradeRow(
      at: r.intOf('occurred_at'),
      kind: kind,
      title: '$label · ${MoneyFormat.yuan(amount)}',
      subtitle: subtitle.isEmpty
          ? '资金${kind == AzTradeKind.buy ? '支出' : '到账'}'
          : subtitle,
      amountText: kind == AzTradeKind.buy
          ? '−${MoneyFormat.yuan(amount)}'
          : '+${MoneyFormat.yuan(amount)}',
      icon: _kindIcon(kind),
      positive: kind != AzTradeKind.buy,
    ));
  }
  // 老资产在交易记录表启用前就已录入，用次表初始金额补一条只读的「初始买入」。
  if (!rows.any((AzTradeRow r) => r.kind == AzTradeKind.buy)) {
    final double initial = ctx.sub?.money(initialAmountColumn) ?? 0;
    final int start = ctx.row.intOf('start_date');
    if (initial > 0 && kinds.contains(AzTradeKind.buy)) {
      rows.add(AzTradeRow(
        at: start,
        kind: AzTradeKind.buy,
        title: '新增录入 · ${MoneyFormat.yuan(initial)}',
        subtitle: AzEntryType.openingLabel,
        amountText: '−${MoneyFormat.yuan(initial)}',
        icon: AppIcons.add,
        positive: false,
      ));
    }
  }
  rows.sort((AzTradeRow a, AzTradeRow b) => b.at.compareTo(a.at));
  return rows;
}

/// 按动作累计金额，只看交易记录表；没有买入记录时把次表初始金额算作买入。
/// 【所属模块】screens/ledger/asset_detail · A7~A11 共用
/// 【实现功能】从共享账本现算各动作合计，供记录概览展示；与历史区兜底行同源，不从展示文本反推数字。
/// 【使用限制】纯内存派生；不写库。
/// 【入参与结果】收 ctx / 允许的动作 / 次表初始金额列名；返回 `Map<AzTradeKind, double>`。
/// 【异常与调用方处理】不抛异常；缺记录返回 0。
Map<AzTradeKind, double> azPhysicalTradeTotals(
  AzAssetDetailContext ctx,
  List<AzTradeKind> kinds,
  String initialAmountColumn,
) {
  final Map<AzTradeKind, double> out = <AzTradeKind, double>{
    for (final AzTradeKind kind in kinds) kind: 0,
  };
  bool hasBuy = false;
  for (final AzRecord r in ctx.data.rowsOf(kAzAssetTradeRecordTable)) {
    if (r.intOf('asset_id') != ctx.assetId) continue;
    final AzTradeKind? kind = switch (r.text('kind')) {
      'buy' => AzTradeKind.buy,
      'sell' => AzTradeKind.sell,
      'rent' => AzTradeKind.rent,
      _ => null,
    };
    if (kind == null || !out.containsKey(kind)) continue;
    if (kind == AzTradeKind.buy) hasBuy = true;
    out[kind] = (out[kind] ?? 0) + r.money('amount');
  }
  if (!hasBuy && out.containsKey(AzTradeKind.buy)) {
    out[AzTradeKind.buy] = ctx.sub?.money(initialAmountColumn) ?? 0;
  }
  return out;
}

/// A7~A11 详情页区块序列：次表信息 → 记录概览 → 历史记录。
/// 【所属模块】screens/ledger/asset_detail · A7~A11 共用
/// 【实现功能】五个薄 section 只需给允许的动作与次表初始金额列名，装配、筛选与兜底都在这里；不在页面写类型判断。
/// 【使用限制】纯展示；不写库；区块级留白由详情页骨架统一插入。
/// 【入参与结果】收 context / AzAssetDetailContext / kinds / initialAmountColumn；返回 `List<Widget>`。
/// 【异常与调用方处理】不抛异常；策略缺失时降级为只展示次表信息。
List<Widget> azPhysicalSections(
  BuildContext context,
  AzAssetDetailContext ctx, {
  required List<AzTradeKind> kinds,
  required String initialAmountColumn,
}) {
  final AzRecord? sub = ctx.sub;
  final List<Widget> out = <Widget>[
    AppFunctionSection(
      title: '${ctx.spec.label} · 专属信息',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: sub == null
            ? Text('尚未录入次表。', style: context.appText.caption)
            : AppInfoGrid(
                items: ctx.policy == null
                    ? azInfoItems(sub)
                    : azPolicyInfoItems(sub, ctx.policy!),
              ),
      ),
    ),
  ];
  if (ctx.policy == null) return out;
  final List<AzTradeRow> rows =
      azPhysicalTradeRows(ctx, kinds, initialAmountColumn);
  final Map<AzTradeKind, double> totals =
      azPhysicalTradeTotals(ctx, kinds, initialAmountColumn);
  return <Widget>[
    ...out,
    AppFunctionSection(
      title: '记录概览',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: AppInfoGrid(items: <AppInfoItem>[
          for (final AzTradeKind kind in kinds)
            AppInfoItem(
              label: '累计${ctx.policy!.tradeLabelOf(_kindCode(kind))}',
              value: MoneyFormat.yuan(totals[kind] ?? 0),
            ),
          AppInfoItem(
            label: '总收益',
            value: MoneyFormat.yuan(ctx.row.money('total_gain')),
          ),
        ]),
      ),
    ),
    AzPhysicalTradeHistory(
      rows: rows,
      kinds: kinds,
      labelOf: (AzTradeKind kind) =>
          ctx.policy!.tradeLabelOf(_kindCode(kind)),
    ),
  ];
}

/// A7~A11 历史记录区：全部 + 策略登记的动作筛选，按日期倒序分组，与账户明细页同形态。
/// 【所属模块】screens/ledger/asset_detail · A7~A11 共用
/// 【实现功能】筛选标签与条数由 widget.kinds 生成，标签带条数、按日期分组走公共 AppLedgerList。
/// 【使用限制】纯展示；筛选状态只在本组件内，不写库。
/// 【入参与结果】构造收归一化行 / 允许的动作 / 动作文案回调；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzPhysicalTradeHistory extends StatefulWidget {
  const AzPhysicalTradeHistory({
    required this.rows,
    required this.kinds,
    required this.labelOf,
  });

  final List<AzTradeRow> rows;
  final List<AzTradeKind> kinds;
  final String Function(AzTradeKind kind) labelOf;

  @override
  State<AzPhysicalTradeHistory> createState() =>
      _AzPhysicalTradeHistoryState();
}

class _AzPhysicalTradeHistoryState extends State<AzPhysicalTradeHistory> {
  AzTradeKind? _filter;

  @override
  Widget build(BuildContext context) {
    final List<AzTradeRow> visible = _filter == null
        ? widget.rows
        : widget.rows
            .where((AzTradeRow r) => r.kind == _filter)
            .toList(growable: false);
    final String emptyText = _filter == null
        ? '暂无历史记录'
        : '暂无${widget.labelOf(_filter!)}记录';
    return AppFunctionSection(
      title: '历史记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppFilterChip(
                    icon: AppIcons.ledger,
                    label: '全部',
                    count: widget.rows.length,
                    selected: _filter == null,
                    onSelected: () => setState(() => _filter = null),
                  ),
                  for (final AzTradeKind kind in widget.kinds) ...<Widget>[
                    const SizedBox(width: AppSpacingSpec.gapXs),
                    AppFilterChip(
                      icon: _kindIcon(kind),
                      label: widget.labelOf(kind),
                      count: widget.rows
                          .where((AzTradeRow r) => r.kind == kind)
                          .length,
                      selected: _filter == kind,
                      onSelected: () => setState(() => _filter = kind),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacingSpec.gapMd),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text(
                  emptyText,
                  style: context.appText.caption,
                  textAlign: TextAlign.center,
                ),
              )
            else
              AppLedgerList(groups: azTradeGroups(visible)),
          ],
        ),
      ),
    );
  }
}
