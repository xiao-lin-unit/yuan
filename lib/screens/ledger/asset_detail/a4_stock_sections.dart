import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart' show AppFilterChip;
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';

// ── A4 股票专属展示 ────────────────────────────────────────────────
//
// 成本价是「加权平均成本」，卖出不重算；实时价由用户自己填，不联网取行情。
// 市值 = 实时价 × 剩余持股数，浮动盈亏 =（实时价 − 成本价）× 剩余持股数。
// 没填实时价时两者显示「—」，不用成本价冒充市价。
//
// 归一化交易行、四筛选与日期分组已上提到 az_asset_detail_shared.dart，
// 本文件只保留股票自己的「把次表列换算成行」和「组装区块」。

/// 【所属模块】screens/ledger · 详情
/// 【实现功能】把股票次表五行换算成持仓概览：成本价 / 实时价 / 持股数 / 市值 / 浮动盈亏。
/// 【使用限制】只读；实时价为空时市值与浮盈为「—」。
/// 【入参与结果】收次表记录；返回 List<AppInfoItem>。
/// 【异常与调用方处理】不抛异常；非法数值按 0 处理。
List<AppInfoItem> _stockOverviewItems(AzRecord sub) {
  final double qty = sub.money('total_quantity');
  final double cost = sub.money('cost_price');
  final Object? raw = sub.fields['current_price'];
  final double current = raw == null ? 0 : sub.money('current_price');
  final bool hasPrice = current > 0;
  return <AppInfoItem>[
    AppInfoItem(label: '成本价', value: MoneyFormat.yuan(cost)),
    AppInfoItem(
      label: '实时价',
      value: hasPrice ? MoneyFormat.yuan(current) : '—',
    ),
    AppInfoItem(label: '持股数', value: azQtyText(qty)),
    AppInfoItem(
      label: '市值',
      value: hasPrice ? MoneyFormat.yuan(current * qty) : '—',
    ),
    AppInfoItem(
      label: '浮动盈亏',
      value: hasPrice ? MoneyFormat.yuan((current - cost) * qty) : '—',
    ),
  ];
}

/// 历史交易记录：买入 / 卖出批次按时间倒序，区分类型与净额。

/// 汇总一只股票的全部交易：买入批次、卖出记录、分红记录，按时间倒序。
/// 新增股票时写入的第一条买入批次就在这里出现；若旧数据没有批次行，
/// 用次表本身补一条「新增录入」，保证新增动作始终有一条交易记录。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从共享账本三张股票附表按 asset_id 收集并归一化交易行；无买入批次时用次表补一条。
/// 【使用限制】只读；不写库；sell_fill 是 FIFO 内部分摊，不展示。
/// 【入参与结果】收 data / assetId / 可选次表记录；返回按时间倒序的 List<AzTradeRow>。
/// 【异常与调用方处理】不抛异常；缺失列按 0 处理。
List<AzTradeRow> _collectStockTrades(
  AzData data,
  int assetId,
  AzRecord? sub,
) {
  final List<AzTradeRow> rows = <AzTradeRow>[];
  for (final AzRecord r in data.rowsOf('az_asset_stock_buy')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double price = r.money('buy_price');
    final double qty = r.money('buy_quantity');
    final double fee = r.money('buy_fee');
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.buy,
      title: '买入 · ${azQtyText(qty)} 股',
      subtitle: '单价 ${MoneyFormat.yuan(price)} · '
          '手续费 ${MoneyFormat.yuan(fee)}',
      amountText: '−${MoneyFormat.yuan(price * qty + fee)}',
      icon: AppIcons.add,
      positive: false,
    ));
  }
  for (final AzRecord r in data.rowsOf('az_asset_stock_sell')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double price = r.money('sell_price');
    final double qty = r.money('sell_quantity');
    final double fee = r.money('sell_fee');
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.sell,
      title: '卖出 · ${azQtyText(qty)} 股',
      subtitle: '单价 ${MoneyFormat.yuan(price)} · '
          '手续费 ${MoneyFormat.yuan(fee)}',
      amountText: '+${MoneyFormat.yuan(price * qty - fee)}',
      icon: AppIcons.transfer,
      positive: true,
    ));
  }
  for (final AzRecord r in data.rowsOf('az_asset_stock_dividend')) {
    if (r.intOf('asset_id') != assetId) continue;
    final String method = r.text('dividend_method');
    final double cash = r.money('dividend_cash');
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.dividend,
      title: '分红 · $method',
      subtitle: cash > 0 ? '现金分红' : '送转 / 无现金',
      amountText: cash > 0
          ? '+${MoneyFormat.yuan(cash)}'
          : MoneyFormat.yuan(0),
      icon: AppIcons.giftMoney,
      positive: true,
    ));
  }
  // 旧版本新增股票没落买入批次，或数据从外部导入：用次表补一条，避免
  // 「新增了一次却没有交易记录」。已有买入批次时不重复补。
  if (sub != null &&
      !rows.any((AzTradeRow r) => r.kind == AzTradeKind.buy)) {
    rows.add(AzTradeRow(
      at: sub.intOf('created_at'),
      kind: AzTradeKind.buy,
      title: '新增录入 · ${azQtyText(sub.money('total_quantity'))} 股',
      subtitle: '成本单价 ${MoneyFormat.yuan(sub.money('cost_price'))} · '
          '手续费 ${MoneyFormat.yuan(sub.money('total_commission'))}',
      amountText: '−${MoneyFormat.yuan(sub.money('total_cost'))}',
      icon: AppIcons.add,
      positive: false,
    ));
  }
  rows.sort((AzTradeRow a, AzTradeRow b) => b.at.compareTo(a.at));
  return rows;
}


/// 历史交易记录：四枚筛选标签 + 与账户页同款的分组流水列表。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 全部 / 买入 / 卖出 / 分红 筛选，标签带条数；选中后只展示对应类型，空态按类型给文案。
/// 【使用限制】纯展示；筛选状态只在本组件内，不写库、不改变共享账本。
/// 【入参与结果】构造收 data / assetId / 可选次表记录；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzStockTradeHistory extends StatefulWidget {
  const AzStockTradeHistory({
    required this.data,
    required this.assetId,
    required this.sub,
  });

  final AzData data;
  final int assetId;
  final AzRecord? sub;

  @override
  State<AzStockTradeHistory> createState() => AzStockTradeHistoryState();
}

class AzStockTradeHistoryState extends State<AzStockTradeHistory> {
  AzTradeFilter _filter = AzTradeFilter.all;

  @override
  Widget build(BuildContext context) {
    final List<AzTradeRow> rows =
        _collectStockTrades(widget.data, widget.assetId, widget.sub);
    final AzTradeKind? kind = azTradeFilterKind(_filter);
    final List<AzTradeRow> visible = kind == null
        ? rows
        : rows
            .where((AzTradeRow r) => r.kind == kind)
            .toList(growable: false);
    return AppFunctionSection(
      title: '历史交易记录',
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
                  for (var i = 0; i < AzTradeFilter.values.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: AppSpacingSpec.gapXs),
                    AppFilterChip(
                      icon: azTradeFilterIcon(AzTradeFilter.values[i]),
                      label: azTradeFilterLabel(AzTradeFilter.values[i]),
                      count: azTradeCount(rows, AzTradeFilter.values[i]),
                      selected: _filter == AzTradeFilter.values[i],
                      onSelected: () => setState(
                        () => _filter = AzTradeFilter.values[i],
                      ),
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
                  azTradeEmptyText(_filter),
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



/// A4 股票专属区块序列：持仓概览 → 历史交易记录。
/// 【所属模块】screens/ledger/asset_detail · A4
/// 【实现功能】按 AzAssetDetailSections 契约交出两段内容；行情更新回调由骨架注入，本文件不读 Provider、不写库。
/// 【使用限制】只在 asset_class='A4' 时由注册表返回；sub 为空时返回空列表，由骨架兜底。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 List<Widget>。
/// 【异常与调用方处理】不抛异常；缺次表不渲染。
class AzStockAssetSections extends AzAssetDetailSections {
  const AzStockAssetSections();

  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    if (sub == null) return const <Widget>[];
    return <Widget>[
      AppFunctionSection(
        title: '持仓概览',
        actionLabel: '更新实时价',
        onAction: ctx.onUpdatePrice,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: AppInfoGrid(items: _stockOverviewItems(sub)),
        ),
      ),
      AzStockTradeHistory(
        data: ctx.data,
        assetId: ctx.assetId,
        sub: sub,
      ),
    ];
  }
}
