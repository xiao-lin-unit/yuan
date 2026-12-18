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
import 'package:yuan/service/ledger/az_controller.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';
import 'package:yuan/service/ledger/az_repayment_service.dart';
import 'package:yuan/styles/hero_backgrounds.dart';
import 'package:yuan/styles/theme_tokens.dart' show AppLayout, AppThemeTokens, AppThemeTokensX;
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/az_sheets.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_context.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_registry.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_sections.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_shared.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/styles/spec/app_spec.dart';

const String _kNotFoundTitle = '负债不存在';
const String _kNotFoundBody = '这条记录可能已被删除。';

/// LiabilityDetailScreen：二级功能页，用公共 [AppDetailPage]，与 home 页
/// [LedgerScreen] 的 [AppHomePage] 明确分开。布局与账户明细页同源：
/// AppSummaryHero → AppFunctionGrid → AppInfoGrid → 类型专属区块（由
/// AzLiabilityDetailRegistry 按 spec.code 分派）；
/// 编辑 / 删除在 header 右上角（与账户明细页一致），其余动作留首屏横排功能格。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】按 debtId 从共享账本取主表行，展示主表 / 次表 / 当期应还，并提供编辑、删除与归档 / 恢复；贷款有可撤回还款时给「撤回还款」入口；打开时自动做一次逾期现算现标。
/// 【使用限制】页面不读库、不写库；编辑与删除、归档与恢复走 AzWriteController，撤回走 AzRepaymentService 唯一编排入口；debtId 无效时展示空态；归档行只留恢复入口；已结清行不摆还款入口但保留撤回与归档；逾期扫描只在打开 / 还款动作时发生，不做定时跨天累计。
/// 【入参与结果】构造收 debtId（由路由 /ledger/debt/:id 传入）；build 返回 AppDetailPage。
/// 【异常与调用方处理】写库异常由 AzWriteController 上抛，本页 try/catch 后用 SnackBar 提示；不吞异常后返回上一页；自动扫描异常不打断页面。
class LiabilityDetailScreen extends StatefulWidget {
  const LiabilityDetailScreen({super.key, required this.debtId});

  final int debtId;

  @override
  State<LiabilityDetailScreen> createState() => _LiabilityDetailScreenState();
}

class _LiabilityDetailScreenState extends State<LiabilityDetailScreen> {
  /// 打开详情只自动扫一次，避免 catalog.load() 触发 rebuild 后再排一帧。
  bool _openingScanned = false;

  @override
  Widget build(BuildContext context) {
    final AzController az = context.watch<AzController>();
    final AzData data = az.data;
    AzRecord? found;
    for (final AzRecord r in data.liabilities) {
      if (r.id == widget.debtId) {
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
    final bool archived = row.boolOf('archived');
    final AppThemeTokens tokens = context.tokens;
    // 类型专属内容只有一个分派点：还款计划表名、当期应还、专属信息都由它给。
    final AzLiabilityDetailSections sections =
        AzLiabilityDetailRegistry.of(spec?.code ?? '');
    final AzTypePolicy? policy =
        spec == null ? null : AzTypePolicies.maybeOf(spec.code);
    final bool isInstallment = sections.isInstallment;
    // 分期提前还清的金额构成所需次表事实：只读快照，弹层不读库、不另算公式。
    final AzSettleFacts settleFacts = AzSettleFacts(
      installmentAmount: sub?.money('installment_amount') ?? 0,
      remainingPrincipal: sub?.money('remaining_principal') ?? 0,
      paidTerms: sub?.intOf('paid_terms') ?? 0,
      totalTerms: sub?.intOf('total_terms') ?? 0,
      annualRate: sub?.money('annual_rate') ?? 0,
      perTermFeeRate: sub?.money('per_term_fee_rate') ?? 0,
    );
    // 提前还款违约金率只用于弹层「参考值」提示，不是唯一真源：
    // 收费与否、按哪个基数、按几年分档都由用户按合同填金额（枚-7）。
    final double penaltyRate = isInstallment
        ? 0
        : (sub?.money('prepay_penalty_rate') ?? 0);
    // 当期应还只从负债侧的待还记录取（要-13）：账户侧只有累计量，查不出本期增量。
    final AzRecord? plan = azCurrentPlan(data, row.id, sections.planTable);
    // 与负债服务同源（要-13）：四项相加，penalty_amount 不能漏。
    final double dueTotal =
        plan == null ? 0 : AzLiabilityService.dueTotalOf(plan.fields);
    final AzLiabilityDetailContext detailCtx = AzLiabilityDetailContext(
      data: data,
      row: row,
      spec: spec,
      sub: sub,
      policy: policy,
      plan: plan,
      dueTotal: dueTotal,
    );
    // 可选的历史还款段由类型 section 自己声明，骨架只按是否有值插留白。
    final Widget? repayHistory =
        sections.buildRepayHistoryBlock(context, detailCtx);

    // 编辑 / 删除上移 header 右上角，与账户明细页同一形态。
    final List<Widget> headerActions = <Widget>[
      IconButton(
        icon: const Icon(AppIcons.edit),
        tooltip: '编辑负债',
        onPressed: () => unawaited(_edit(context, data, row, spec)),
      ),
      IconButton(
        icon: const Icon(AppIcons.trash),
        tooltip: '删除负债',
        onPressed: () => unawaited(_remove(context, row, spec)),
      ),
    ];
    // 撤回入口只认最后一笔有效还款；页面只读共享账本，不读库。
    AzRecord? lastRepay;
    for (final AzRecord r in data.rowsOf('az_liability_loan_repay')) {
      if (r.intOf('liability_id') != row.id || r.text('state') != 'paid') {
        continue;
      }
      final AzRecord? cur = lastRepay;
      if (cur == null ||
          r.intOf('repaid_at') > cur.intOf('repaid_at') ||
          (r.intOf('repaid_at') == cur.intOf('repaid_at') && r.id > cur.id)) {
        lastRepay = r;
      }
    }
    // 功能入口按类型策略给；只登记已有实现入口的动作。
    final List<AppFloatingAction> actions = <AppFloatingAction>[];
    for (final String code in policy?.actions ??
        const <String>['repay', 'prepay', 'edit', 'delete']) {
      if (code == 'edit' || code == 'delete') continue;
      // 归档 = 收起但留痕：归档态只留「恢复」，不再摆任何债务动作。
      if (archived && code != 'archive') continue;
      // 已结清是派生状态：不摆死按钮，但撤回最后一次还款必须留着
      // （统-16 能把 settled 回溯成 normal，冻结它会切断撤回链路）。
      if (status == 'settled' && (code == 'repay' || code == 'prepay')) {
        continue;
      }
      switch (code) {
        case 'archive':
          actions.add(AppFloatingAction(
            label: archived ? '恢复' : '归档',
            icon: archived ? AppIcons.unarchive : AppIcons.archive,
            onPressed: () => unawaited(_toggleArchive(context, row, archived)),
          ));
          break;
        case 'repay':
          actions.add(AppFloatingAction(
            label: plan == null ? '登记还款' : '还本期',
            icon: AppIcons.repay,
            emphasized: true,
            onPressed: () => unawaited(_repay(context, row, plan, dueTotal,
                isInstallment: isInstallment,
                prepay: false,
                penaltyRate: penaltyRate,
                settleFacts: settleFacts)),
          ));
          break;
        case 'prepay':
          actions.add(AppFloatingAction(
            label: isInstallment ? '提前还清' : '提前还款',
            icon: AppIcons.add,
            onPressed: () => unawaited(_repay(context, row, plan, dueTotal,
                isInstallment: isInstallment,
                prepay: true,
                penaltyRate: penaltyRate,
                settleFacts: settleFacts)),
          ));
          break;
        case 'withdraw':
          // 分期本轮不做；没有可撤回还款时不摆死按钮。
          if (isInstallment || lastRepay == null) break;
          final AzRecord target = lastRepay!;
          actions.add(AppFloatingAction(
            label: '撤回还款',
            icon: AppIcons.refresh,
            onPressed: () => unawaited(_withdraw(context, row, target)),
          ));
          break;
      }
    }

    // IF-Z20「软件不打开不处理数据」：进入详情这一刻现算现标逾期，
    // 不再把内部维护动作摆成首屏功能格（正常数据点了 0 条、看起来没效果）。
    // 还款动作前 _repay 里还有一次 quiet 扫描兜底，两处同一服务入口。
    if (!_openingScanned) {
      _openingScanned = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_scanOpeningOverdue(row.id, isInstallment));
      });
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
              asset: HeroBackgrounds.of('liabilityDetail'),
              child: AppSummaryHero(
                emphasized: false,
                label: policy?.amountLabel ?? '剩余待还本金',
                value: MoneyFormat.yuan0(amount),
                caption: '',
                accent: tokens.expense,
                // 负债页单独定主角：次要指标放主表的「总亏损」与「状态」，
                // 与待还本金同属金额语义；类型留在信息网格里，不重复。
                secondary: <AppInfoItem>[
                  AppInfoItem(
                    label: '总亏损',
                    value: MoneyFormat.yuan(row.money('total_loss')),
                  ),
                  AppInfoItem(
                    label: '状态',
                    value: azLiabilityStateLabel(status),
                  ),
                ],
              ),
            ),
          ),
          // ★ 留白按层级查表：主角 → 操作 md → 主信息 lg
          //   → 附表大区块 xl → 组内 md。与资产 / 账户详情页同一套节奏。
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapMd),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
              child: AppFunctionGrid(actions: actions),
            ),
          ],
          const SizedBox(height: AppSpacingSpec.gapLg),
          sections.buildDueBlock(context, detailCtx),
          const SizedBox(height: AppSpacingSpec.gapMd),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: AppInfoGrid(
              items: azInfoItems(row),
              groupLabel: '负债信息',
            ),
          ),
          if (spec != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXl),
            sections.buildSubInfoBlock(context, detailCtx),
          ],
          if (repayHistory != null) ...<Widget>[
            const SizedBox(height: AppSpacingSpec.gapXl),
            repayHistory,
          ],
        ],
      ),
    );
  }

  /// 还款：先现算逾期，再弹动作表，最后走全库唯一的跨模块编排入口。
  /// 【所属模块】screens/ledger · 详情
  /// 【实现功能】常规还本期调 repayLoanInstallment；主动提前还款 / 分期结清调 prepay；写库失败只提示、不跳页。
  /// 【使用限制】页面不拆金额、不判断该不该收违约金、不直接调账户出账；写库异常不吞。
  /// 【入参与结果】收 context / 主表行 / 当期计划 / 建议金额 / 是否分期 / 是否提前 / 违约金参考费率；返回 `Future<void>`。
  /// 【异常与调用方处理】服务抛异常时 SnackBar 提示「还款未生效」，保持页面与旧快照；调用方必须判 mounted。
  Future<void> _repay(
    BuildContext context,
    AzRecord row,
    AzRecord? plan,
    double dueTotal, {
    required bool isInstallment,
    required bool prepay,
    required AzSettleFacts settleFacts,
    double penaltyRate = 0,
  }) async {
    await _scanOverdue(context, row.id, isInstallment, quiet: true);
    if (!context.mounted) return;
    // 入口分发：债务类型 × 还款方式 = 四个独立弹层，一个对应一个。
    // 没有自动计划（一次性 / 随借随还 / 计划被取消）时本质上是主动登记还款，
    // 走提前还款弹层，但 hasCurrentPlan 为 false、不给「先还本期」开关。
    final bool prepayMode = prepay || plan == null;
    final String title = plan == null
        ? '登记还款'
        : (prepay ? (isInstallment ? '提前还清' : '提前还款') : '还本期');
    final String sheetName = row.text('name');
    final int defaultAccountId = row.intOf('link_account_id');
    try {
      final AzRepaymentService service = context.read<AzRepaymentService>();
      if (!isInstallment && !prepayMode) {
        // ① 贷款 · 还本期 → IF-Z16
        final LoanCurrentRepayResult? r = await showLoanCurrentRepaySheet(
          context,
          name: sheetName,
          suggestedAmount: dueTotal,
          title: title,
          defaultAccountId: defaultAccountId,
        );
        if (r == null || !context.mounted) return;
        if (!_hasRepayAccount(context, r.repayAccountId)) return;
        await service.repayLoanInstallment(
          liabilityId: row.id,
          planId: plan!.id,
          amount: r.amount,
          repaidAt: DateTime.now(),
          repayAccountId: r.repayAccountId,
          isInstallment: false,
        );
      } else if (isInstallment && !prepayMode) {
        // ② 分期 · 还本期 → IF-Z16
        final InstallmentCurrentRepayResult? r =
            await showInstallmentCurrentRepaySheet(
          context,
          name: sheetName,
          suggestedAmount: dueTotal,
          title: title,
          defaultAccountId: defaultAccountId,
        );
        if (r == null || !context.mounted) return;
        if (!_hasRepayAccount(context, r.repayAccountId)) return;
        await service.repayLoanInstallment(
          liabilityId: row.id,
          planId: plan!.id,
          amount: r.amount,
          repaidAt: DateTime.now(),
          repayAccountId: r.repayAccountId,
          isInstallment: true,
        );
      } else if (!isInstallment && prepayMode) {
        // ③ 贷款 · 提前还款（含无计划登记还款）→ IF-Z17
        final LoanPrepayResult? result = await showLoanPrepaySheet(
          context,
          name: sheetName,
          suggestedAmount: dueTotal,
          hasCurrentPlan: plan != null,
          penaltyRate: penaltyRate,
          title: title,
          defaultAccountId: defaultAccountId,
        );
        if (result == null || !context.mounted) return;
        if (!_hasRepayAccount(context, result.repayAccountId)) return;
        await service.prepay(AzPrepayRequest(
          liabilityId: row.id,
          amount: result.amount,
          repaidAt: DateTime.now(),
          repayAccountId: result.repayAccountId,
          isInstallment: false,
          settleRule: null,
          ruleRatio: null,
          serviceFee: null,
          payCurrentTerm: result.payCurrentTerm,
          hasPenalty: result.hasPenalty,
          penaltyOverride: result.penaltyOverride,
        ));
      } else {
        // ④ 分期 · 提前还清 → IF-Z18（信用卡 / 消费分期的常规操作）
        final InstallmentPrepayResult? result =
            await showInstallmentPrepaySheet(
          context,
          name: sheetName,
          facts: settleFacts,
          title: title,
          defaultAccountId: defaultAccountId,
        );
        if (result == null || !context.mounted) return;
        if (!_hasRepayAccount(context, result.repayAccountId)) return;
        await service.prepay(AzPrepayRequest(
          liabilityId: row.id,
          amount: result.amount,
          repaidAt: DateTime.now(),
          repayAccountId: result.repayAccountId,
          isInstallment: true,
          settleRule: result.settleRule,
          ruleRatio: result.ruleRatio,
          serviceFee: result.serviceFee,
          payCurrentTerm: false,
          hasPenalty: false,
          penaltyOverride: null,
        ));
      }
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('还款未生效：${AppErrorText.of(e)}');
      }
    }
  }

  /// 四个入口共用的「无可用账户」提示：页面级工具，不是业务组件复用层。
  bool _hasRepayAccount(BuildContext context, int? accountId) {
    if (accountId != null) return true;
    AppFeedback.of(context)
        .warning('请先到「账户」页新建一个流动资金账户，再回来还款');
    return false;
  }

  /// 归档 / 恢复：与资产详情页同形态，走 AzWriteController 的负债生命周期入口。
  /// 【所属模块】screens/ledger · 详情
  /// 【实现功能】切换主表 archived 标记；只收起或恢复这笔负债，不改次表、还款记录与账户流水。
  /// 【使用限制】页面不直接调 DAO / LifecycleService；结清（settled）与归档互不代替。
  /// 【入参与结果】收 context / 主表行 / 当前归档态；返回 `Future<void>`。
  /// 【异常与调用方处理】写库异常只提示、不跳页，保持旧快照。
  Future<void> _toggleArchive(
    BuildContext context,
    AzRecord row,
    bool archived,
  ) async {
    try {
      await context
          .read<AzWriteController>()
          .setLiabilityArchived(row.id, !archived);
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('操作失败：${AppErrorText.of(e)}');
      }
    }
  }

  /// 撤回最后一次还款：二次确认后把该笔记录标「已撤回」并回溯整笔债。  /// 撤回最后一次还款：二次确认后走全库唯一的跨模块编排入口。
  /// 【所属模块】screens/ledger · 详情
  /// 【实现功能】弹层带出最后一笔还款信息，确认后调 AzRepaymentService.withdrawLastRepay；成功给一条提示，失败只提示不跳页。
  /// 【使用限制】页面不回溯金额、不删记录、不直接调账户入账；写库异常不吞；调用方必须判 mounted。
  /// 【入参与结果】收 context / 主表行 / 最后一笔还款记录；返回 `Future<void>`。
  /// 【异常与调用方处理】服务抛异常时 SnackBar 提示「撤回未生效」，保持页面与旧快照。
  Future<void> _withdraw(
    BuildContext context,
    AzRecord row,
    AzRecord lastRepay,
  ) async {
    bool done = false;
    try {
      await showAzWithdrawSheet(
        context,
        name: row.text('name'),
        amount: lastRepay.money('repaid_amount'),
        repaidAt: lastRepay.intOf('repaid_at'),
        termNo: lastRepay.intOf('term_no'),
        onWithdraw: () async {
          await context.read<AzRepaymentService>().withdrawLastRepay(
                liabilityId: row.id,
              );
          done = true;
        },
      );
      if (done && context.mounted) {
        AppFeedback.of(context)
            .success('已撤回最后一次还款，债务与账户余额回到还款前');
      }
    } catch (e) {
      if (context.mounted) {
        AppFeedback.of(context).error('撤回未生效：${AppErrorText.of(e)}');
      }
    }
  }

  /// 打开详情时的自动逾期扫描：本帧结束后跑一次，异常静默、不打断页面。
  /// 【所属模块】screens/ledger · 详情
  /// 【实现功能】用 State 自己的 context 调 quiet 扫描，避免跨帧捕获 build 参数 context。
  /// 【使用限制】只在 _openingScanned 为 false 时由 postFrame 回调触发一次。
  /// 【入参与结果】收 liabilityId / 是否分期；返回 `Future<void>`，调用方用 unawaited。
  /// 【异常与调用方处理】未挂载时直接返回；扫描异常由 _scanOverdue 静默兜底。
  Future<void> _scanOpeningOverdue(int liabilityId, bool isInstallment) async {
    if (!mounted) return;
    await _scanOverdue(context, liabilityId, isInstallment, quiet: true);
  }

  /// 打开详情 / 执行还款前现算现标逾期（软件不打开不处理数据）。
  /// 【所属模块】screens/ledger · 详情
  /// 【实现功能】调 AzWriteController.scanOverdue 在唯一事务里标逾期、算罚息与复利、累加总亏损；页面不再单独暴露「检查逾期」入口。
  /// 【使用限制】不做定时跨天累计；当前两个调用点都是 quiet=true（自动后台扫描），不弹提示、不打断页面。
  /// 【入参与结果】收 context / liabilityId / 是否分期 / quiet；返回 `Future<void>`。
  /// 【异常与调用方处理】自动扫描异常静默保持旧快照；还款动作前的扫描失败不阻断后续流程。
  Future<void> _scanOverdue(
    BuildContext context,
    int liabilityId,
    bool isInstallment, {
    bool quiet = false,
  }) async {
    try {
      final int changed = await context
          .read<AzWriteController>()
          .scanOverdue(liabilityId, isInstallment: isInstallment);
      if (!quiet && changed > 0 && context.mounted) {
        AppFeedback.of(context).success('已标记 $changed 条逾期记录');
      }
    } catch (e) {
      if (!quiet && context.mounted) {
        AppFeedback.of(context).error('逾期检查失败：${AppErrorText.of(e)}');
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
