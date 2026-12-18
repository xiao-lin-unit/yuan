import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppEmpty, AppErrorText, AppFeedback, AppSceneryFrame;

import 'package:yuan/database/ledger/az_math.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/components/function/app_detail_page.dart';
import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_grid.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/service/ledger/az_asset_loan_service.dart';
import 'package:yuan/service/ledger/az_physical_trade_service.dart';
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/service/ledger/az_other_invest_service.dart';
import 'package:yuan/service/ledger/az_stock_trade_service.dart';
import 'package:yuan/styles/hero_backgrounds.dart';
import 'package:yuan/styles/theme_tokens.dart' show AppLayout;
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/az_sheets.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_registry.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';
import 'package:yuan/styles/spec/app_spec.dart';

const String _kNotFoundTitle = '资产不存在';
const String _kNotFoundBody = '这条记录可能已被删除。';

/// AssetDetailScreen：二级功能页，用公共 [AppDetailPage]，与 home 页
/// [LedgerScreen] 的 [AppHomePage] 明确分开。布局与账户明细页同源：
/// AppSummaryHero → AppFunctionGrid → AppInfoGrid → 类型专属区块（由
/// AzAssetDetailRegistry 按 spec.code 分派，各类型文件只交区块序列）；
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
            label: spec?.code == 'A6' ? '追加买入' : '再次买入',
            icon: AppIcons.add,
            onPressed: () => unawaited(switch (spec?.code) {
              'A5' => _buyAgainFund(context, row, sub),
              'A6' => _a6Buy(context, row, sub),
              'A9' || 'A10' || 'A11' => _physicalBuy(context, row, sub),
              _ => _buyAgain(context, row),
            }),
          ));
          break;
        case 'sell':
          actions.add(AppFloatingAction(
            label: '卖出',
            icon: AppIcons.transfer,
            onPressed: () => unawaited(switch (spec?.code) {
              'A5' => _sellFund(context, row, sub, data),
              'A6' => _a6Sell(context, row, sub),
              'A7' || 'A8' || 'A9' || 'A10' || 'A11' =>
                _physicalSell(context, row, sub),
              _ => _sell(context, row, sub),
            }),
          ));
          break;
        case 'dividend':
          actions.add(AppFloatingAction(
            label: '登记分红',
            icon: AppIcons.giftMoney,
            onPressed: () =>
                unawaited(_stockDividend(context, row, sub, data)),
          ));
          break;
        case 'rent':
          actions.add(AppFloatingAction(
            label: '登记出租',
            icon: AppIcons.giftMoney,
            onPressed: () =>
                unawaited(_physicalRent(context, row, sub)),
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
                    : MoneyFormat.yuan0(currentValue),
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
            for (final Widget section
                in AzAssetDetailRegistry.of(spec.code).build(
                    context,
                    AzAssetDetailContext(
                      data: data,
                      row: row,
                      spec: spec,
                      sub: sub,
                      policy: policy,
                      onUpdatePrice: () =>
                          unawaited(_updatePrice(context, row)),
                      onUpdateNav: () =>
                          unawaited(_updateNav(context, row, sub)),
                      onConfirmIncome: (int recordId) =>
                          _confirmA6Income(context, row, recordId),
                    ),
                  )) ...<Widget>[
              const SizedBox(height: AppSpacingSpec.gapXl),
              section,
            ],
            const SizedBox(height: AppSpacingSpec.gapMd),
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
    final AzStockBuyDraft? draft = await showAzStockBuySheet(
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
    final AzStockSellDraft? draft = await showAzStockSellSheet(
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

  /// A4「登记分红」：把持仓事实交给弹层，收每 10 股方案后交给唯一服务。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】从共享账本现算 AzStockDividendFacts 给弹层做实时计算提示；结果由 AzStockTradeService.dividend 按同一真源写库。
  /// 【使用限制】页面不碰事务、账户流水与分红公式；缺次表直接返回；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行 / 共享账本；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _stockDividend(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
    AzData data,
  ) async {
    if (sub == null) return;
    final AzStockDividendDraft? draft = await showAzStockDividendSheet(
      context,
      facts: AzStockDividendFacts.of(data, row.id, sub),
      defaultAccountId: row.intOf('link_account_id'),
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzStockTradeService>().dividend(
            assetId: row.id,
            cashPer10: draft.cashPer10,
            transferPer10: draft.transferPer10,
            bonusPer10: draft.bonusPer10,
            accountId: draft.accountId,
            occurredAt: draft.occurredAt,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('登记失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 实时价由用户自己填，不联网查询；清空表示暂不估值。
  Future<void> _updatePrice(BuildContext context, AzRecord row) async {
    final double? price = await showAzStockPriceSheet(context);
    if (!context.mounted || price == null) return;
    try {
      await context.read<AzStockTradeService>().updateCurrentPrice(
            assetId: row.id,
            price: price > 0 ? price : null,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A7~A11「再次买入」：策略声明要不要累加占比，弹层收完交给唯一服务。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】按类型策略决定是否要「本次买入占比」，调对应买入弹层后交给 AzPhysicalTradeService。
  /// 【使用限制】页面不碰事务与账户流水；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _physicalBuy(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final AzTypePolicy? policy =
        AzTypePolicies.maybeOf(row.text('asset_class'));
    final bool requiresShareRatio =
        policy?.buyAccumulateRatioColumn.isNotEmpty ?? false;
    final AzPhysicalBuyDraft? draft = await showAzPhysicalBuySheet(
      context,
      defaultAccountId: row.intOf('link_account_id'),
      requiresShareRatio: requiresShareRatio,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzPhysicalTradeService>().record(
            assetId: row.id,
            kind: 'buy',
            amount: draft.amount,
            accountId: draft.accountId,
            shareRatio: draft.shareRatio,
            occurredAt: draft.occurredAt,
            note: draft.note,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('登记失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A7~A11「卖出」：按估值卖出的类型由策略给出固定金额，整笔卖出后返回上一页。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】从次表读当前估值、按策略决定是否只读金额与是否处置资产，调对应卖出弹层后交给 AzPhysicalTradeService。
  /// 【使用限制】页面不碰事务与账户流水；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _physicalSell(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final AzTypePolicy? policy =
        AzTypePolicies.maybeOf(row.text('asset_class'));
    double? fixedAmount;
    if (policy?.sellAtValuationColumn.isNotEmpty ?? false) {
      final double valuation = sub?.money(policy!.sellAtValuationColumn) ?? 0;
      if (valuation <= 0) {
        AppFeedback.of(context).error('请先录入当前估值再卖出');
        return;
      }
      fixedAmount = valuation;
    }
    final bool disposeOnSell = policy?.sellDisposesAsset ?? false;
    final AzPhysicalSellDraft? draft = await showAzPhysicalSellSheet(
      context,
      defaultAccountId: row.intOf('link_account_id'),
      fixedAmount: fixedAmount,
      disposeOnSell: disposeOnSell,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzPhysicalTradeService>().record(
            assetId: row.id,
            kind: 'sell',
            amount: draft.amount,
            accountId: draft.accountId,
            occurredAt: draft.occurredAt,
            note: draft.note,
          );
      // 房产 / 车辆整笔卖出后资产已软删，详情页不再有可展示的主表行，直接返回上一页。
      if (disposeOnSell && context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('登记失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A7~A11「登记出租」：调对应出租弹层后交给唯一服务。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】调登记出租弹层收完金额、出租起止日、到账日、到账账户与备注，交给 AzPhysicalTradeService。
  /// 【使用限制】页面不碰事务与账户流水；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _physicalRent(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    final AzPhysicalRentDraft? draft = await showAzPhysicalRentSheet(
      context,
      defaultAccountId: row.intOf('link_account_id'),
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzPhysicalTradeService>().record(
            assetId: row.id,
            kind: 'rent',
            amount: draft.amount,
            accountId: draft.accountId,
            occurredAt: draft.occurredAt,
            period: draft.period,
            note: draft.note,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('登记失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A6 其他投资「追加买入」：调对应买入弹层后交给 AzOtherInvestService.buy。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】从共享账本现算当前市值作默认账户回落依据，收表单结果后调用买入接口；页面不碰事务与账户流水。
  /// 【使用限制】只用于 A6；sub 为空直接返回；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _a6Buy(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    if (sub == null) return;
    int defaultAccount = sub.intOf('account_id');
    if (defaultAccount <= 0) defaultAccount = row.intOf('link_account_id');
    final AzOtherInvestBuyDraft? draft = await showAzOtherInvestBuySheet(
      context,
      defaultAccountId: defaultAccount,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzOtherInvestService>().buy(
            assetId: row.id,
            amount: draft.amount,
            debit: draft.debit,
            accountId: draft.accountId > 0 ? draft.accountId : null,
            note: draft.note,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('操作失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A6 其他投资「卖出」：调对应卖出弹层后交给 AzOtherInvestService.sell。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】从共享账本现算可卖出额度作提示阈值（含卖出时自动确认的已到期收益），收表单结果（含超阈值确认）后调用卖出接口。
  /// 【使用限制】只用于 A6；sub 为空直接返回；不拿展示市值去多弹一次确认；写库异常只提示不关闭页面。
  /// 【入参与结果】收 context / 主表行 / 次表行；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示，不重新抛出。
  Future<void> _a6Sell(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    if (sub == null) return;
    // 卖出时服务会在同事务自动确认已到期收益，阈值按确认后的可卖出额度算。
    final double maxAmount = AzMath.otherInvestSellableOf(
        context.read<AzController>().data, row.id, sub);
    int defaultAccount = sub.intOf('account_id');
    if (defaultAccount <= 0) defaultAccount = row.intOf('link_account_id');
    final AzOtherInvestSellDraft? draft = await showAzOtherInvestSellSheet(
      context,
      maxAmount: maxAmount,
      defaultAccountId: defaultAccount,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzOtherInvestService>().sell(
            assetId: row.id,
            amount: draft.amount,
            accountId: draft.accountId,
            note: draft.note,
            allowOver: draft.allowOver,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('操作失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// A6 收益记录确认到账：动作留在骨架，service 负责状态与总收益写回。
  /// 【所属模块】screens/ledger · 资产详情骨架
  /// 【实现功能】把记录 id 交给唯一交易服务；成功后由服务刷新共享账本。
  /// 【使用限制】只用于 A6；写库异常只提示不重新抛出。
  /// 【入参与结果】收 context / 主表行 / 记录 id；返回 `Future<void>`。
  /// 【异常与调用方处理】服务异常经 AppErrorText 清洗后提示。
  Future<void> _confirmA6Income(
    BuildContext context,
    AzRecord row,
    int recordId,
  ) async {
    try {
      await context.read<AzOtherInvestService>().confirmIncome(
            assetId: row.id,
            recordId: recordId,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('确认失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 基金卖出：先按买入批次算好「已解锁份额 / 锁定份额 / 最近解锁日」，
  /// 弹层按卖出数量决定直接执行还是先确认，再把参数交给唯一交易服务；
  /// 页面不碰 FIFO、事务与账户流水。
  Future<void> _sellFund(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
    AzData data,
  ) async {
    if (sub == null) return;
    final AzFundSellable sellable = azFundSellableFromData(data, row.id, sub);
    final AzFundSellDraft? draft = await showAzFundSellSheet(
      context,
      defaultAccountId: sub.intOf('default_account_id'),
      totalQuantity: sub.money('quantity'),
      sellable: sellable.quantity,
      locked: sellable.locked,
      nextUnlockAt: sellable.nextUnlockAt,
    );
    if (draft == null || !context.mounted) return;
    try {
      await context.read<AzFundTradeService>().sell(
            assetId: row.id,
            nav: draft.nav,
            quantity: draft.quantity,
            redemptionFee: draft.fee,
            accountId: draft.accountId,
            allowLocked: draft.allowLocked,
          );
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('卖出失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 当前净值由用户自己填，不联网查询；基金列不允许清空，必须大于 0。
  Future<void> _updateNav(
    BuildContext context,
    AzRecord row,
    AzRecord? sub,
  ) async {
    if (sub == null) return;
    final double? nav = await showAzFundNavSheet(
      context,
      currentNav: sub.money('current_nav'),
    );
    if (nav == null || !context.mounted) return;
    try {
      await context.read<AzFundTradeService>().updateCurrentNav(
            assetId: row.id,
            nav: nav,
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
