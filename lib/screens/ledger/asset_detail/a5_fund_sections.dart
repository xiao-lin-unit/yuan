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

// ── A5 基金专属展示 ────────────────────────────────────────────────
//
// 成本净值 cost_nav 只在买入（含补录）时重算，卖出与改当前净值都不动它；
// 当前市值 = 当前净值 × 持有份额，浮动盈亏 =（当前净值 − 成本净值）× 份额。
// 可卖份额计算已上提到 az_asset_detail_shared.dart（骨架卖出弹层也要用）。
// 「成本净值怎么算」区块按用户提交保持注释停用，保留在此文件便于随时恢复。

/// 基金持仓概览：成本净值 / 当前净值 / 份额 / 市值 / 浮盈 / 收益 / 费用。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】把基金次表换算成持仓概览，并带出成本净值的当前等式。
/// 【使用限制】只读；清仓后份额为 0 时市值与浮盈按 0 展示。
/// 【入参与结果】收次表记录；返回 List<AppInfoItem>。
/// 【异常与调用方处理】不抛异常；非法数值按 0 处理。
List<AppInfoItem> _fundOverviewItems(AzRecord sub) {
  final double qty = sub.money('quantity');
  final double cost = sub.money('cost_nav');
  final double nav = sub.money('current_nav');
  final double total = sub.money('total_cost');
  return <AppInfoItem>[
    AppInfoItem(label: '成本净值', value: MoneyFormat.yuan(cost)),
    AppInfoItem(label: '当前净值', value: MoneyFormat.yuan(nav)),
    AppInfoItem(label: '持有份额', value: azQtyText(qty)),
    AppInfoItem(label: '当前市值', value: MoneyFormat.yuan(nav * qty)),
    AppInfoItem(
      label: '浮动盈亏',
      value: MoneyFormat.yuan((nav - cost) * qty),
    ),
    // AppInfoItem(
    //   label: '成本净值计算',
    //   value: qty <= 1e-9
    //       ? '已清仓 · 成本净值保留 ${MoneyFormat.yuan(cost)}'
    //       : '${MoneyFormat.yuan(total)} ÷ ${azQtyText(qty)} 份 = '
    //           '${MoneyFormat.yuan(cost)}',
    // ),
    AppInfoItem(
      label: '确认收入',
      value: MoneyFormat.yuan(sub.money('confirmed_income')),
    ),
    AppInfoItem(
      label: '累计赎回费',
      value: MoneyFormat.yuan(sub.money('total_redemption_fee')),
    ),
  ];
}

//
// /// 成本净值怎么算：把软件里全部会写 cost_nav 的入口与当前代入值摊开。
// /// 【所属模块】screens/ledger · 详情
// /// 【实现功能】只读展示四条口径（补录 / 首次买入 / 再次买入 / 卖出与改净值不重算）与当前等式。
// /// 【使用限制】纯展示，不写库、不推演未来收益；文案与 AzFundTradeService 的公式一一对应。
// /// 【入参与结果】构造收次表记录；build 返回 AppFunctionSection。
// /// 【异常与调用方处理】不抛异常。
// class _FundCostSection extends StatelessWidget {
//   const _FundCostSection({required this.sub});
//
//   final AzRecord sub;
//
//   @override
//   Widget build(BuildContext context) {
//     final double qty = sub.money('quantity');
//     final double cost = sub.money('cost_nav');
//     final double total = sub.money('total_cost');
//     final List<String> lines = <String>[
//       '当前：总成本 ${MoneyFormat.yuan(total)} ÷ 持有份额 ${azQtyText(qty)} 份'
//           ' = 成本净值 ${MoneyFormat.yuan(cost)}',
//       '历史补录：成本净值 = 填写的成本净值；总成本 = 成本净值 × 份额。',
//       '首次买入：份额 =（买入金额 − 买入金额 × 费率）÷ 买入净值；'
//           '成本净值 = 买入金额 ÷ 份额（手续费摊进成本）。',
//       '再次买入：成本净值 =（原总成本 + 买入金额）÷（原份额 + 本次份额）。',
//       '卖出 / 更新当前净值：成本净值不重算；'
//           '卖出只按它结转总成本，当前净值由「更新当前净值」单独改。',
//     ];
//     if (qty <= 1e-9) {
//       lines.insert(1, '已清仓：份额为 0，成本净值保留为最后一次买入的'
//           '加权成本，不代表仍有持仓。');
//     }
//     return AppFunctionSection(
//       title: '成本净值怎么算',
//       child: Padding(
//         padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           mainAxisSize: MainAxisSize.min,
//           children: <Widget>[
//             for (final String line in lines) ...<Widget>[
//               Padding(
//                 padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
//                 child: Text(line, style: context.appText.caption),
//               ),
//             ],
//           ],
//         ),
//       ),
//     );
//   }
// }


/// 汇总一只基金的全部交易：买入批次、卖出记录、分红记录，按时间倒序。
/// 新增基金时写入的第一条买入批次就在这里出现；旧数据无批次时补一条「新增录入」。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从共享账本三张基金附表按 asset_id 收集并归一化交易行；sell_fill 是 FIFO 内部分摊，不展示。
/// 【使用限制】只读；不写库；买入金额按「净值 × 份额 ÷（1 − 费率）」还原。
/// 【入参与结果】收 data / assetId / 可选次表记录；返回按时间倒序的 List<AzTradeRow>。
/// 【异常与调用方处理】不抛异常；缺失列按 0 处理。
List<AzTradeRow> _collectFundTrades(
  AzData data,
  int assetId,
  AzRecord? sub,
) {
  final List<AzTradeRow> rows = <AzTradeRow>[];
  for (final AzRecord r in data.rowsOf('az_asset_fund_buy')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double nav = r.money('buy_nav');
    final double qty = r.money('buy_quantity');
    final double rate = r.money('buy_fee_rate');
    final double amount =
        rate > 0 && rate < 1 ? nav * qty / (1 - rate) : nav * qty;
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.buy,
      title: '买入 · ${azQtyText(qty)} 份',
      subtitle: '净值 ${MoneyFormat.yuan(nav)} · '
          '费率 ${_percentText(rate)}',
      amountText: '−${MoneyFormat.yuan(amount)}',
      icon: AppIcons.add,
      positive: false,
    ));
  }
  for (final AzRecord r in data.rowsOf('az_asset_fund_sell')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double nav = r.money('sell_nav');
    final double qty = r.money('sell_quantity');
    final double fee = r.money('redemption_fee');
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.sell,
      title: '卖出 · ${azQtyText(qty)} 份',
      subtitle: '净值 ${MoneyFormat.yuan(nav)} · '
          '赎回费 ${MoneyFormat.yuan(fee)}',
      amountText: '+${MoneyFormat.yuan(nav * qty - fee)}',
      icon: AppIcons.transfer,
      positive: true,
    ));
  }
  for (final AzRecord r in data.rowsOf('az_asset_fund_dividend')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double cash = r.money('dividend_amount');
    rows.add(AzTradeRow(
      at: r.intOf('created_at'),
      kind: AzTradeKind.dividend,
      title: '分红 · ${MoneyFormat.yuan(cash)}',
      subtitle: '净值 ${MoneyFormat.yuan(r.money('nav_before'))} → '
          '${MoneyFormat.yuan(r.money('nav_after'))}',
      amountText: '+${MoneyFormat.yuan(cash)}',
      icon: AppIcons.giftMoney,
      positive: true,
    ));
  }
  if (sub != null &&
      !rows.any((AzTradeRow r) => r.kind == AzTradeKind.buy)) {
    rows.add(AzTradeRow(
      at: sub.intOf('created_at'),
      kind: AzTradeKind.buy,
      title: '新增录入 · ${azQtyText(sub.money('quantity'))} 份',
      subtitle: '成本净值 ${MoneyFormat.yuan(sub.money('cost_nav'))}',
      amountText: '−${MoneyFormat.yuan(sub.money('total_cost'))}',
      icon: AppIcons.add,
      positive: false,
    ));
  }
  rows.sort((AzTradeRow a, AzTradeRow b) => b.at.compareTo(a.at));
  return rows;
}


String _percentText(double v) {
  final String s = (v * 100).toStringAsFixed(2);
  final String trimmed = s.contains('.')
      ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : s;
  return '$trimmed%';
}


/// 基金历史交易记录：与股票同形态的四枚筛选标签 + 分组流水列表。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 全部 / 买入 / 卖出 / 分红 筛选，标签带条数；选中后只展示对应类型，空态按类型给文案。
/// 【使用限制】纯展示；筛选状态只在本组件内，不写库、不改变共享账本。
/// 【入参与结果】构造收 data / assetId / 次表记录；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzFundTradeHistory extends StatefulWidget {
  const AzFundTradeHistory({
    required this.data,
    required this.assetId,
    required this.sub,
  });

  final AzData data;
  final int assetId;
  final AzRecord sub;

  @override
  State<AzFundTradeHistory> createState() => AzFundTradeHistoryState();
}

class AzFundTradeHistoryState extends State<AzFundTradeHistory> {
  AzTradeFilter _filter = AzTradeFilter.all;

  @override
  Widget build(BuildContext context) {
    final List<AzTradeRow> rows =
        _collectFundTrades(widget.data, widget.assetId, widget.sub);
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


/// A5 基金专属区块序列：持仓概览 → 历史交易记录。
/// 【所属模块】screens/ledger/asset_detail · A5
/// 【实现功能】按 AzAssetDetailSections 契约交出两段内容；当前净值更新回调由骨架注入，本文件不读 Provider、不写库。
/// 【使用限制】只在 asset_class='A5' 时由注册表返回；sub 为空时返回空列表，由骨架兜底。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 List<Widget>。
/// 【异常与调用方处理】不抛异常；缺次表不渲染。
class AzFundAssetSections extends AzAssetDetailSections {
  const AzFundAssetSections();

  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    if (sub == null) return const <Widget>[];
    return <Widget>[
      AppFunctionSection(
        title: '持仓概览',
        actionLabel: '更新当前净值',
        onAction: ctx.onUpdateNav,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: AppInfoGrid(items: _fundOverviewItems(sub)),
        ),
      ),
      AzFundTradeHistory(
        data: ctx.data,
        assetId: ctx.assetId,
        sub: sub,
      ),
    ];
  }
}
