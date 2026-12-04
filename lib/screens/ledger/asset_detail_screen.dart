import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppEmpty, AppErrorText, AppFeedback, AppSceneryFrame;

import '../../database/ledger/az_math.dart';
import '../../database/ledger/az_record.dart';
import '../../database/ledger/az_schema.dart';
import 'package:yuan/components/function/app_detail_page.dart';
import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_grid.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/data/app_row_tile.dart';
import 'package:yuan/components/icons/app_icons.dart';
import '../../service/core/az_type_policy.dart';
import '../../service/ledger/az_controller.dart';
import '../../service/ledger/az_stock_trade_service.dart';
import '../../styles/hero_backgrounds.dart';
import '../../styles/theme_tokens.dart';
import '../../utils/money_format.dart';
import 'az_sheets.dart';
import 'widgets/az_cards.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import '../../styles/app_typography.dart';

const String _kNotFoundTitle = '资产不存在';
const String _kNotFoundBody = '这条记录可能已被删除。';
const String _kNoSub = '尚未录入次表。';
const String _kSubSection = '专属信息';
const String _kAttachSection = '关联记录';

/// AssetDetailScreen：二级功能页，用公共 [AppDetailPage]，与 home 页
/// [LedgerScreen] 的 [AppHomePage] 明确分开。布局与账户明细页同源：
/// AppSummaryHero → AppFunctionGrid → AppInfoGrid → AppFunctionSection；
/// 编辑 / 删除在 header 右上角（与账户明细页一致），其余动作留首屏横排功能格。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 assetId 从共享账本取主表行，展示主表 / 次表 / 全部关联附表，并提供编辑与删除。
/// 【使用限制】页面不读库、不写库；编辑与删除走 AzWriteController；assetId 无效时展示空态。
/// 【入参与结果】构造收 assetId（由路由 /ledger/asset/:id 传入）；build 返回 AppDetailPage。
/// 【异常与调用方处理】写库异常由 AzWriteController 上抛，本页 try/catch 后用 SnackBar 提示；不吞异常后返回上一页。
class AssetDetailScreen extends StatelessWidget {
  const AssetDetailScreen({super.key, required this.assetId});

  final int assetId;

  @override
  Widget build(BuildContext context) {
    final AzController az = context.watch<AzController>();
    final AzData data = az.data;
    AzRecord? found;
    for (final AzRecord r in data.assets) {
      if (r.id == assetId) {
        found = r;
        break;
      }
    }
    if (found == null) {
      return AppDetailPage(
        title: _kNotFoundTitle,
        brandHeader: true,
        child: AppEmpty(
          icon: AppIcons.warning,
          message: _kNotFoundTitle,
          description: _kNotFoundBody,
        ),
      );
    }
    final AzRecord row = found;
    final AzTypeSpec? spec = data.typOf(row);
    final AzRecord? sub = spec == null ? null : data.subFor(row.id, spec.subTable);
    final double amount = spec == null
        ? 0
        : AzMath.valueOf(data, row, spec);
    final String status = row.text('status');

    // 功能入口按类型策略给：只摆已实现的动作，不摆点不动的空按钮。
    final AzTypePolicy? policy =
        spec == null ? null : AzTypePolicies.maybeOf(spec.code);
    final bool archived = row.boolOf('archived');
    final List<Widget> headerActions = <Widget>[
      IconButton(
        icon: const Icon(AppIcons.edit),
        tooltip: '编辑资产',
        onPressed: () => unawaited(_edit(context, data, row, spec)),
      ),
      IconButton(
        icon: const Icon(AppIcons.trash),
        tooltip: '删除资产',
        onPressed: () => unawaited(_remove(context, row, spec)),
      ),
    ];
    // 编辑 / 删除已上移 header，功能格只摆类型专属动作。
    final List<AppFloatingAction> actions = <AppFloatingAction>[];
    for (final String code
        in policy?.actions ?? const <String>['edit', 'archive', 'delete']) {
      if (code == 'edit' || code == 'delete') continue;
      switch (code) {
        case 'archive':
          actions.add(AppFloatingAction(
            label: archived ? '恢复' : '归档',
            icon: archived ? AppIcons.unarchive : AppIcons.archive,
            onPressed: () => unawaited(_toggleArchive(context, row, archived)),
          ));
          break;
        case 'buyAgain':
          actions.add(AppFloatingAction(
            label: '再次买入',
            icon: AppIcons.add,
            onPressed: () => unawaited(_buyAgain(context, row)),
          ));
          break;
        case 'sell':
          actions.add(AppFloatingAction(
            label: '卖出',
            icon: AppIcons.transfer,
            onPressed: () => unawaited(_sell(context, row, sub)),
          ));
          break;
      }
    }

    return AppDetailPage(
      title: row.text('name').isEmpty ? '详情' : row.text('name'),
      brandHeader: true,
      actions: headerActions,
      // 不再有右下悬浮层，底部留白回到常规值。
      padding: const EdgeInsets.fromLTRB(
        0,
        AppLayout.pageTop,
        0,
        AppLayout.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppSceneryFrame(
              asset: HeroBackgrounds.of('assetDetail'),
              child: AppSummaryHero(
                emphasized: true,
                label: policy?.amountLabel ?? '当前估值 / 成本',
                value: MoneyFormat.yuan0(amount),
                caption: '',
                accent: null,
                // 资产页单独定主角：次要指标放与主角同源的「总收益」，
                // 而不是把已经在信息网格里出现过的「类型」再摆一遍。
                secondary: <AppInfoItem>[
                  AppInfoItem(
                    label: '总收益',
                    value: MoneyFormat.yuan(row.money('total_gain')),
                  ),
                  AppInfoItem(
                    label: '状态',
                    value: status.isEmpty ? '正常' : status,
                  ),
                ],
              ),
            ),
          ),
          // ★ 留白按层级查表，不再一路 sm 等权排队：
          //   主角 → 操作层 md（紧跟）→ 主信息组 lg（拉开）
          //   → 附表大区块 xl（最松）→ 组内 md（收紧）。
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapMd),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
              child: AppFunctionGrid(actions: actions),
            ),
          ],
          const SizedBox(height: AppSpacingSpec.gapLg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppInfoGrid(
              items: azInfoItems(row),
              groupLabel: '资产信息',
            ),
          ),
          if (spec != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXl),
            if (spec.code == 'A4' && sub != null) ...<Widget>[
              AppFunctionSection(
                title: '持仓概览',
                actionLabel: '更新实时价',
                onAction: () => unawaited(_updatePrice(context, row)),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
                  child: AppInfoGrid(items: _stockOverviewItems(sub)),
                ),
              ),
              const SizedBox(height: AppSpacingSpec.gapXl),
              _stockHistorySection(context, data, row.id),
              const SizedBox(height: AppSpacingSpec.gapMd),
            ] else ...<Widget>[
              AppFunctionSection(
                title: '${spec.label} · $_kSubSection',
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacingSpec.gapMd),
                  child: sub == null
                      ? Text(_kNoSub, style: context.appText.caption)
                      : AppInfoGrid(
                          items: policy == null
                              ? azInfoItems(sub)
                              : azPolicyInfoItems(sub, policy),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacingSpec.gapMd),
            ],
            AppFunctionSection(
              title: _kAttachSection,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: azAttachedSections(
                    data,
                    row.id,
                    'asset',
                    spec.subTable,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 归档 / 恢复：走 AzWriteController 的唯一生命周期入口。
  Future<void> _toggleArchive(
    BuildContext context,
    AzRecord row,
    bool archived,
  ) async {
    try {
      await context
          .read<AzWriteController>()
          .setAssetArchived(row.id, !archived);
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('操作失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 编辑：声明式表单带出主表 + 次表已有值，交给 AzWriteController 同事务更新。
  Future<void> _edit(
    BuildContext context,
    AzData data,
    AzRecord row,
    AzTypeSpec? spec,
  ) async {
    if (spec == null) return;
    final AzEntryDraft? draft = await showAzEntrySheet(
      context,
      spec,
      initialData: data,
      editId: row.id,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzWriteController>().updateEntry(
            spec,
            row.id,
            draft.mainValues,
            draft.subValues,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 再次买入：弹层收集参数后交给唯一交易服务，页面不碰事务与 SQL。
  Future<void> _buyAgain(BuildContext context, AzRecord row) async {
    final AzStockActionDraft? draft = await showAzStockBuySheet(
      context,
      defaultAccountId: row.intOf('link_account_id'),
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzStockTradeService>().buyAgain(
            assetId: row.id,
            price: draft.price,
            quantity: draft.quantity,
            fee: draft.fee,
            debit: draft.debit,
            accountId: draft.accountId,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('买入失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 卖出：最多只能卖当前持股数；资金由服务自动划入所选账户。
  Future<void> _sell(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final AzStockActionDraft? draft = await showAzStockSellSheet(
      context,
      defaultAccountId: row.intOf('link_account_id'),
      maxQuantity: sub?.money('total_quantity') ?? 0,
    );
    if (draft == null || !context.mounted) return;
    final int accountId = draft.accountId ?? 0;
    if (accountId <= 0) {
      AppFeedback.of(context).error('请选择到账账户');
      return;
    }
    try {
      await context.read<AzStockTradeService>().sell(
            assetId: row.id,
            price: draft.price,
            quantity: draft.quantity,
            fee: draft.fee,
            accountId: accountId,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('卖出失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 实时价由用户自己填，不联网查询；清空表示暂不估值。
  Future<void> _updatePrice(BuildContext context, AzRecord row) async {
    final AzStockActionDraft? draft = await showAzStockPriceSheet(context);
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzStockTradeService>().updateCurrentPrice(
            assetId: row.id,
            price: draft.price > 0 ? draft.price : null,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 删除：二次确认后软删，成功才返回上一页。
  Future<void> _remove(
    BuildContext context,
    AzRecord row,
    AzTypeSpec? spec,
  ) async {
    if (spec == null) return;
    bool deleted = false;
    await showAzDeleteSheet(
      context,
      name: row.text('name'),
      onDelete: () async {
        await context.read<AzWriteController>().removeEntry(
              spec,
              row.id,
              '详情页删除',
            );
        deleted = true;
      },
    );
    // 弹层关掉之后再返回上一页，避免在已卸载的 context 上叠两次关闭。
    if (deleted && context.mounted) context.pop();
  }
}

// ── 股票专属展示 ────────────────────────────────────────────────────
//
// 成本价是「加权平均成本」，卖出不重算；实时价由用户自己填，不联网取行情。
// 市值 = 实时价 × 剩余持股数，浮动盈亏 =（实时价 − 成本价）× 剩余持股数。
// 没填实时价时两者显示「—」，不用成本价冒充市价。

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
    AppInfoItem(label: '持股数', value: _qty(qty)),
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
Widget _stockHistorySection(BuildContext context, AzData data, int assetId) {
  final List<_StockTradeRow> rows = <_StockTradeRow>[
    for (final AzRecord r in data.rowsOf('az_asset_stock_buy'))
      if (r.intOf('asset_id') == assetId)
        _StockTradeRow(
          at: r.intOf('created_at'),
          buy: true,
          price: r.money('buy_price'),
          quantity: r.money('buy_quantity'),
          fee: r.money('buy_fee'),
        ),
    for (final AzRecord r in data.rowsOf('az_asset_stock_sell'))
      if (r.intOf('asset_id') == assetId)
        _StockTradeRow(
          at: r.intOf('created_at'),
          buy: false,
          price: r.money('sell_price'),
          quantity: r.money('sell_quantity'),
          fee: r.money('sell_fee'),
        ),
  ]..sort((_StockTradeRow a, _StockTradeRow b) => b.at.compareTo(a.at));

  return AppFunctionSection(
    title: '历史交易记录',
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: rows.isEmpty
          ? Text('暂无交易记录', style: context.appText.caption)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final _StockTradeRow r in rows)
                  Padding(
                    padding: const EdgeInsets.only(
                        bottom: AppSpacingSpec.gapXs),
                    child: AppRowTile(
                      title: '${r.buy ? '买入' : '卖出'} · ${_qty(r.quantity)} 股',
                      subtitle: '单价 ${MoneyFormat.yuan(r.price)} · '
                          '手续费 ${MoneyFormat.yuan(r.fee)} · ${_date(r.at)}',
                      leading: Icon(
                        r.buy ? AppIcons.add : AppIcons.transfer,
                        size: AppIconSize.medium,
                      ),
                      trailing: Text(
                        '${r.buy ? '−' : '+'}${MoneyFormat.yuan(r.net)}',
                        style: context.appText.amount.copyWith(
                          color: r.buy ? context.tokens.expense : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    ),
  );
}

String _qty(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

String _date(int ms) {
  if (ms <= 0) return '';
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

class _StockTradeRow {
  const _StockTradeRow({
    required this.at,
    required this.buy,
    required this.price,
    required this.quantity,
    required this.fee,
  });

  final int at;
  final bool buy;
  final double price;
  final double quantity;
  final double fee;

  /// 买入支出＝价×量＋手续费；卖出到手＝价×量−手续费。
  double get net => price * quantity + (buy ? fee : -fee);
}
