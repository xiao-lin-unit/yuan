import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppEmpty, AppErrorText, AppFeedback, AppFilterChip, AppSceneryFrame;

import '../../database/ledger/az_math.dart';
import '../../database/ledger/az_record.dart';
import '../../database/ledger/az_schema.dart';
import 'package:yuan/components/function/app_detail_page.dart';
import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_grid.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import '../../service/core/az_type_policy.dart';
import '../../service/ledger/az_asset_loan_service.dart';
import '../../service/ledger/az_controller.dart';
import '../../service/ledger/az_fund_trade_service.dart';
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

/// AssetDetailScreen：二级功能页，用公共 [AppDetailPage]，与 home 页
/// [LedgerScreen] 的 [AppHomePage] 明确分开。布局与账户明细页同源：
/// AppSummaryHero → AppFunctionGrid → AppInfoGrid → AppFunctionSection；
/// 编辑 / 删除在 header 右上角（与账户明细页一致），其余动作留首屏横排功能格。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 assetId 从共享账本取主表行；Hero 主内容按类型展示当前值（待还本金 / 当前市值 / 当前估值），并展示主表 / 次表 / 股票交易历史与编辑删除。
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
    final double? currentValue = spec == null
        ? null
        : AzMath.assetCurrentValueOf(data, row, spec);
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
            onPressed: () => unawaited(policy?.code == 'A5'
                ? _buyAgainFund(context, row, sub)
                : _buyAgain(context, row)),
          ));
          break;
        case 'sell':
          actions.add(AppFloatingAction(
            label: '卖出',
            icon: AppIcons.transfer,
            onPressed: () => unawaited(_sell(context, row, sub)),
          ));
          break;
        case 'repay':
          actions.add(AppFloatingAction(
            label: '登记收回',
            icon: AppIcons.repay,
            emphasized: true,
            onPressed: () => unawaited(_repay(context, row, sub, data)),
          ));
          break;
        case 'badDebt':
          actions.add(AppFloatingAction(
            label: (sub?.text('repay_state') ?? '') == 'bad'
                ? '取消坏账'
                : '标记坏账',
            icon: AppIcons.warning,
            onPressed: () => unawaited(_toggleBadDebt(context, row, sub)),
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
                label: policy?.currentValueLabel ?? '当前值',
                value: currentValue == null
                    ? '—'
                    : MoneyFormat.yuan0(currentValue!),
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
            if (spec.code == 'A3' && sub != null) ...<Widget>[
              _LoanOverview(data: data, assetId: row.id, sub: sub),
              const SizedBox(height: AppSpacingSpec.gapXl),
              _LoanInterestHistory(data: data, assetId: row.id),
              const SizedBox(height: AppSpacingSpec.gapXl),
              _LoanRepayHistory(data: data, assetId: row.id),
              const SizedBox(height: AppSpacingSpec.gapMd),
            ] else if (spec.code == 'A4' && sub != null) ...<Widget>[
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
              _StockTradeHistory(
                data: data,
                assetId: row.id,
                sub: sub,
              ),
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

  /// 基金再次买入：弹层收净值 / 金额 / 费率，份额与加权成本由服务算。
  Future<void> _buyAgainFund(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final AzFundBuyDraft? draft = await showAzFundBuySheet(
      context,
      defaultAccountId: sub?.intOf('default_account_id') ?? 0,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzFundTradeService>().buyAgain(
            assetId: row.id,
            nav: draft.nav,
            amount: draft.amount,
            feeRate: draft.feeRate,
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

  /// A3 登记收回：弹层只收金额 / 方式 / 日期 / 备注，拆分与写库交给服务。
  Future<void> _repay(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
    AzData data,
  ) async {
    final double principal = sub?.money('amount') ?? 0;
    final double repaid = sub?.money('repaid_amount') ?? 0;
    double pendingInterest = 0;
    for (final AzRecord r in data.rowsOf('az_asset_loan_interest')) {
      if (r.intOf('asset_id') != row.id) continue;
      final String state = r.text('state');
      if (state == 'inactive' || state == 'pending') {
        pendingInterest += r.money('amount');
      }
    }
    final AzLoanRepayDraft? draft = await showAzLoanRepaySheet(
      context,
      remainingPrincipal: principal - repaid,
      pendingInterest: pendingInterest,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzAssetLoanService>().repay(
            assetId: row.id,
            amount: draft.amount,
            method: draft.method,
            repaidAt: draft.repaidAt,
            note: draft.note,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('收回失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 坏账标记由用户主动切换，二次确认后只切收益公式。
  Future<void> _toggleBadDebt(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final bool bad = (sub?.text('repay_state') ?? '') == 'bad';
    await showAzLoanBadDebtSheet(
      context,
      name: row.text('name'),
      bad: bad,
      onConfirm: () async {
        try {
          await context.read<AzAssetLoanService>().setBadDebt(
                assetId: row.id,
                bad: !bad,
              );
        } catch (e) {
          if (context.mounted) {
            AppFeedback.of(context).error('操作失败：${AppErrorText.of(e)}');
          }
        }
      },
    );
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
/// 历史交易记录的三种业务类型；「新增录入」归入买入。
enum _StockTradeKind { buy, sell, dividend }

/// 与账户明细页「出账 / 入账」同形态的筛选标签。
enum _StockTradeFilter { all, buy, sell, dividend }

String _stockFilterLabel(_StockTradeFilter f) => switch (f) {
      _StockTradeFilter.all => '全部',
      _StockTradeFilter.buy => '买入',
      _StockTradeFilter.sell => '卖出',
      _StockTradeFilter.dividend => '分红',
    };

IconData _stockFilterIcon(_StockTradeFilter f) => switch (f) {
      _StockTradeFilter.all => AppIcons.ledger,
      _StockTradeFilter.buy => AppIcons.add,
      _StockTradeFilter.sell => AppIcons.transfer,
      _StockTradeFilter.dividend => AppIcons.giftMoney,
    };

_StockTradeKind? _filterKind(_StockTradeFilter f) => switch (f) {
      _StockTradeFilter.all => null,
      _StockTradeFilter.buy => _StockTradeKind.buy,
      _StockTradeFilter.sell => _StockTradeKind.sell,
      _StockTradeFilter.dividend => _StockTradeKind.dividend,
    };

String _stockEmptyText(_StockTradeFilter f) => switch (f) {
      _StockTradeFilter.all => '暂无交易记录',
      _StockTradeFilter.buy => '暂无买入记录',
      _StockTradeFilter.sell => '暂无卖出记录',
      _StockTradeFilter.dividend => '暂无分红记录',
    };

/// 一条历史交易：已按业务类型归一化，供筛选与分组复用。
class _StockTradeRow {
  const _StockTradeRow({
    required this.at,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.amountText,
    required this.icon,
    required this.positive,
  });

  final int at;
  final _StockTradeKind kind;
  final String title;
  final String subtitle;
  final String amountText;
  final IconData icon;

  /// true 取入账语义色，false 取出账语义色。
  final bool positive;
}

/// 汇总一只股票的全部交易：买入批次、卖出记录、分红记录，按时间倒序。
/// 新增股票时写入的第一条买入批次就在这里出现；若旧数据没有批次行，
/// 用次表本身补一条「新增录入」，保证新增动作始终有一条交易记录。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从共享账本三张股票附表按 asset_id 收集并归一化交易行；无买入批次时用次表补一条。
/// 【使用限制】只读；不写库；sell_fill 是 FIFO 内部分摊，不展示。
/// 【入参与结果】收 data / assetId / 可选次表记录；返回按时间倒序的 List<_StockTradeRow>。
/// 【异常与调用方处理】不抛异常；缺失列按 0 处理。
List<_StockTradeRow> _collectStockTrades(
  AzData data,
  int assetId,
  AzRecord? sub,
) {
  final List<_StockTradeRow> rows = <_StockTradeRow>[];
  for (final AzRecord r in data.rowsOf('az_asset_stock_buy')) {
    if (r.intOf('asset_id') != assetId) continue;
    final double price = r.money('buy_price');
    final double qty = r.money('buy_quantity');
    final double fee = r.money('buy_fee');
    rows.add(_StockTradeRow(
      at: r.intOf('created_at'),
      kind: _StockTradeKind.buy,
      title: '买入 · ${_qty(qty)} 股',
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
    rows.add(_StockTradeRow(
      at: r.intOf('created_at'),
      kind: _StockTradeKind.sell,
      title: '卖出 · ${_qty(qty)} 股',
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
    rows.add(_StockTradeRow(
      at: r.intOf('created_at'),
      kind: _StockTradeKind.dividend,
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
      !rows.any((_StockTradeRow r) => r.kind == _StockTradeKind.buy)) {
    rows.add(_StockTradeRow(
      at: sub.intOf('created_at'),
      kind: _StockTradeKind.buy,
      title: '新增录入 · ${_qty(sub.money('total_quantity'))} 股',
      subtitle: '成本单价 ${MoneyFormat.yuan(sub.money('cost_price'))} · '
          '手续费 ${MoneyFormat.yuan(sub.money('total_commission'))}',
      amountText: '−${MoneyFormat.yuan(sub.money('total_cost'))}',
      icon: AppIcons.add,
      positive: false,
    ));
  }
  rows.sort((_StockTradeRow a, _StockTradeRow b) => b.at.compareTo(a.at));
  return rows;
}

int _stockCount(List<_StockTradeRow> rows, _StockTradeFilter f) {
  final _StockTradeKind? kind = _filterKind(f);
  if (kind == null) return rows.length;
  return rows
      .where((_StockTradeRow r) => r.kind == kind)
      .length;
}

/// 按交易日期分组，复用账户明细页的 AppLedgerList 形态。
List<AppLedgerGroupData> _stockGroups(List<_StockTradeRow> rows) {
  final Map<String, List<AppLedgerRowData>> grouped =
      <String, List<AppLedgerRowData>>{};
  for (final _StockTradeRow r in rows) {
    final String label = _date(r.at).isEmpty ? '未标日期' : _date(r.at);
    grouped.putIfAbsent(label, () => <AppLedgerRowData>[]).add(
          AppLedgerRowData(
            title: r.title,
            subtitle: r.subtitle,
            amountText: r.amountText,
            icon: r.icon,
            positive: r.positive,
          ),
        );
  }
  return <AppLedgerGroupData>[
    for (final MapEntry<String, List<AppLedgerRowData>> e in grouped.entries)
      AppLedgerGroupData(dateLabel: e.key, rows: e.value),
  ];
}

/// 历史交易记录：四枚筛选标签 + 与账户页同款的分组流水列表。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 全部 / 买入 / 卖出 / 分红 筛选，标签带条数；选中后只展示对应类型，空态按类型给文案。
/// 【使用限制】纯展示；筛选状态只在本组件内，不写库、不改变共享账本。
/// 【入参与结果】构造收 data / assetId / 可选次表记录；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class _StockTradeHistory extends StatefulWidget {
  const _StockTradeHistory({
    required this.data,
    required this.assetId,
    required this.sub,
  });

  final AzData data;
  final int assetId;
  final AzRecord? sub;

  @override
  State<_StockTradeHistory> createState() => _StockTradeHistoryState();
}

class _StockTradeHistoryState extends State<_StockTradeHistory> {
  _StockTradeFilter _filter = _StockTradeFilter.all;

  @override
  Widget build(BuildContext context) {
    final List<_StockTradeRow> rows =
        _collectStockTrades(widget.data, widget.assetId, widget.sub);
    final _StockTradeKind? kind = _filterKind(_filter);
    final List<_StockTradeRow> visible = kind == null
        ? rows
        : rows
            .where((_StockTradeRow r) => r.kind == kind)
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
                  for (var i = 0; i < _StockTradeFilter.values.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: AppSpacingSpec.gapXs),
                    AppFilterChip(
                      icon: _stockFilterIcon(_StockTradeFilter.values[i]),
                      label: _stockFilterLabel(_StockTradeFilter.values[i]),
                      count: _stockCount(rows, _StockTradeFilter.values[i]),
                      selected: _filter == _StockTradeFilter.values[i],
                      onSelected: () => setState(
                        () => _filter = _StockTradeFilter.values[i],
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
                  _stockEmptyText(_filter),
                  style: context.appText.caption,
                  textAlign: TextAlign.center,
                ),
              )
            else
              AppLedgerList(groups: _stockGroups(visible)),
          ],
        ),
      ),
    );
  }
}

String _qty(double v) =>
    v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

String _date(int ms) {
  if (ms <= 0) return '';
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

// ── A3 借出的钱专属展示 ─────────────────────────────────────────────
//
// 确认收回 = 已还本金 + 累计已收利息；待还本金 = 借出金额 − 已还本金。
// 坏账时总收益改按「确认收回 − 借出金额」，可为负，由服务写回主表。

const Map<String, String> _kLoanStateLabels = <String, String>{
  'normal': '正常',
  'partial': '部分收回',
  'collected': '已收回',
  'bad': '可能收不回',
  'inactive': '未生效',
  'pending': '待还',
  'paid': '已还',
  'cancelled': '已取消',
};

List<AzRecord> _loanRows(AzData data, String table, int assetId) {
  final List<AzRecord> rows = <AzRecord>[];
  for (final AzRecord r in data.rowsOf(table)) {
    if (r.intOf('asset_id') == assetId) rows.add(r);
  }
  return rows;
}

/// A3 收回概览：借出、已还、待还、确认收回、累计已收利息、状态与下期应计利息。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从共享账本现算 A3 收回进度，全部只读，不写库。
/// 【使用限制】只用于 A3；未付月息按周期字符串升序取第一条作「下期」。
/// 【入参与结果】构造收 data / assetId / 次表记录；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常；缺列按 0 处理。
class _LoanOverview extends StatelessWidget {
  const _LoanOverview({
    required this.data,
    required this.assetId,
    required this.sub,
  });

  final AzData data;
  final int assetId;
  final AzRecord sub;

  @override
  Widget build(BuildContext context) {
    final double amount = sub.money('amount');
    final double repaid = sub.money('repaid_amount');
    final double confirmed = sub.money('confirmed_repaid');
    final double remaining0 = amount - repaid;
    final double remaining = remaining0 > 0 ? remaining0 : 0;
    final List<AzRecord> unpaid = _loanRows(
            data, 'az_asset_loan_interest', assetId)
        .where((AzRecord r) =>
            r.text('state') == 'inactive' || r.text('state') == 'pending')
        .toList(growable: false)
      ..sort((AzRecord a, AzRecord b) =>
          a.text('period').compareTo(b.text('period')));
    final double nextInterest = unpaid.fold<double>(
        0.0, (double sum, AzRecord r) => sum + r.money('amount'));
    return AppFunctionSection(
      title: '收回概览',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: AppInfoGrid(items: <AppInfoItem>[
          AppInfoItem(label: '借出金额', value: MoneyFormat.yuan(amount)),
          AppInfoItem(label: '已还本金', value: MoneyFormat.yuan(repaid)),
          AppInfoItem(label: '待还本金', value: MoneyFormat.yuan(remaining)),
          AppInfoItem(label: '确认收回', value: MoneyFormat.yuan(confirmed)),
          AppInfoItem(
              label: '累计已收利息',
              value: MoneyFormat.yuan(confirmed - repaid)),
          AppInfoItem(
            label: '回收状态',
            value: _kLoanStateLabels[sub.text('repay_state')] ?? '正常',
          ),
          AppInfoItem(
            label: '下期应计利息',
            value: unpaid.isEmpty
                ? '—'
                : '${MoneyFormat.yuan(nextInterest)} · ${unpaid.first.text('period')}',
          ),
        ]),
      ),
    );
  }
}

/// A3 月息记录：按周期倒序列出每期应计利息与状态，不展示内部清偿分摊。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从 az_asset_loan_interest 现算展示，空态给一句占位。
/// 【使用限制】只读；往期金额已在生成时算定，页面不重算。
/// 【入参与结果】构造收 data / assetId；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class _LoanInterestHistory extends StatelessWidget {
  const _LoanInterestHistory({required this.data, required this.assetId});

  final AzData data;
  final int assetId;

  @override
  Widget build(BuildContext context) {
    final List<AzRecord> rows =
        _loanRows(data, 'az_asset_loan_interest', assetId)
          ..sort((AzRecord a, AzRecord b) =>
              b.text('period').compareTo(a.text('period')));
    return AppFunctionSection(
      title: '月息记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text('暂无月息记录', style: context.appText.caption),
              )
            : AppInfoGrid(items: <AppInfoItem>[
                for (final AzRecord r in rows)
                  AppInfoItem(
                    label: '${r.text('period')} 月息',
                    value: '${MoneyFormat.yuan(r.money('amount'))} · '
                        '${_kLoanStateLabels[r.text('state')] ?? r.text('state')}',
                  ),
              ]),
      ),
    );
  }
}

/// A3 收回记录：按实际收回日期倒序分组，与账户明细页同一套流水列表形态。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从 az_asset_loan_repay 现算展示，区分还本金 / 还本息与本金 / 利息拆分。
/// 【使用限制】只读；金额由服务在写入时算定，页面只格式化。
/// 【入参与结果】构造收 data / assetId；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class _LoanRepayHistory extends StatelessWidget {
  const _LoanRepayHistory({required this.data, required this.assetId});

  final AzData data;
  final int assetId;

  @override
  Widget build(BuildContext context) {
    final List<AzRecord> rows = _loanRows(data, 'az_asset_loan_repay', assetId)
      ..sort((AzRecord a, AzRecord b) =>
          b.intOf('repaid_at').compareTo(a.intOf('repaid_at')));
    final Map<String, List<AppLedgerRowData>> grouped =
        <String, List<AppLedgerRowData>>{};
    for (final AzRecord r in rows) {
      final double principal = r.money('principal_part');
      final double interest = r.money('interest_part');
      final String note = r.text('note');
      final String label =
          _date(r.intOf('repaid_at')).isEmpty ? '未标日期' : _date(r.intOf('repaid_at'));
      grouped.putIfAbsent(label, () => <AppLedgerRowData>[]).add(
            AppLedgerRowData(
              title: r.text('method'),
              subtitle: '本金 ${MoneyFormat.yuan(principal)} · '
                  '利息 ${MoneyFormat.yuan(interest)}'
                  '${note.isEmpty ? '' : ' · $note'}',
              amountText: '+${MoneyFormat.yuan(principal + interest)}',
              icon: AppIcons.repay,
              positive: true,
            ),
          );
    }
    return AppFunctionSection(
      title: '收回记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text('暂无收回记录', style: context.appText.caption),
              )
            : AppLedgerList(groups: <AppLedgerGroupData>[
                for (final MapEntry<String, List<AppLedgerRowData>> e
                    in grouped.entries)
                  AppLedgerGroupData(dateLabel: e.key, rows: e.value),
              ]),
      ),
    );
  }
}
