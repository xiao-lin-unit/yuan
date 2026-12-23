import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/components.dart'
    show
        AppDisclosure,
        AppEmpty,
        AppErrorText,
        AppFeedback,
        AppFloatAction,
        AppFloatButton,
        AppIcons,
        AppPageHeader,
        AppSceneryFrame,
        AppSegmentOption,
        AppSegmentTabs,
        AppSheetShell,
        AppSurface,
        ConfirmSheetContent,
        SheetCancelAction,
        SheetHeader;
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/screens/entry/widgets/flow_day_cards.dart';
import 'package:yuan/screens/entry/widgets/flow_sheets/expense_record_sheet.dart';
import 'package:yuan/screens/entry/widgets/flow_sheets/income_record_sheet.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/service/flow/flow_catalog.dart';
import 'package:yuan/service/flow/flow_query_facade.dart';
import 'package:yuan/service/flow/flow_reimburse_service.dart';
import 'package:yuan/service/flow/flow_write_controller.dart';
import 'package:yuan/styles/hero_backgrounds.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/components/scaffold/app_page_scaffold.dart';

part 'entry_screen/flow_hero.dart';
part 'entry_screen/flow_week_chart.dart';

// ── 页面私有文案（样式一律走全局层）─────────────────────────────
const String _kPageTitle = '记账';
const String _kPageSubtitle = '记下每一笔收支，账目从这里开始清晰';
const String _kEmptyTitle = '还没有记过一笔';
const String _kEmptyDescription = '点右下角 ＋，选「记支出」或「记收入」。';

/// 支出 / 收入两本账（资债页 `_AzTab` 的同款业务差异行）。
enum _FlowTab { expense, income }

/// 收支首页：与资债页同构，用 [AppSegmentTabs] 分成「支出 / 收入」两本账。
/// 风景摘要卡随分段换主数字；每段只挂「本周支出 / 本周收入」周记录与
/// 对应的日记录列表，两侧数据互不相加、互不补位。数据全部来自
/// [FlowCatalog] 的一次读库快照，页面只画不算口径；写动作交给
/// [FlowWriteController] 单一入口。
class EntryScreen extends StatefulWidget {
  const EntryScreen({super.key});

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  /// 分段：支出 / 收入，默认支出；切换只换视图，不写库、不重算口径。
  _FlowTab _tab = _FlowTab.expense;

  /// FAB 展开态（AppDisclosure 受控，组件自己不持有状态）。
  Set<String> _expanded = const <String>{};

  void _closeFab() => setState(() => _expanded = const <String>{});

  Future<void> _addExpense() async {
    _closeFab();
    final FlowRecordDraft? draft = await showExpenseRecordSheet(context);
    if (draft == null || !mounted) return;
    try {
      await context.read<FlowWriteController>().recordExpense(draft);
    } catch (e) {
      if (mounted) AppFeedback.of(context).error('记支出失败：${AppErrorText.of(e)}');
    }
  }

  Future<void> _addIncome() async {
    _closeFab();
    final FlowRecordDraft? draft = await showIncomeRecordSheet(context);
    if (draft == null || !mounted) return;
    try {
      await context.read<FlowWriteController>().recordIncome(draft);
    } catch (e) {
      if (mounted) AppFeedback.of(context).error('记收入失败：${AppErrorText.of(e)}');
    }
  }

  /// 删除确认：真撤销，删单据 + 删对应流水 + 余额回滚，不进回收站。
  Future<void> _deleteRecord(FlowRecord record) async {
    final int? id = record.id;
    if (id == null) return;
    await showFlowDeleteSheet(context, id, '${record.kind.label} ${record.amount.toStringAsFixed(2)} 元');
  }

  /// 报销到账销账：整体销账、不计收入统计，资金回账走账户侧。
  Future<void> _settleReimbursement(FlowRecord record) async {
    final int? id = record.id;
    if (id == null) return;
    await showFlowReimburseSheet(context, id, record.accountId);
  }

  @override
  Widget build(BuildContext context) {
    final FlowCatalog catalog = context.watch<FlowCatalog>();
    final FlowHomeSnapshot? snapshot = catalog.snapshot;
    final FlowMonthSummary month = snapshot?.month ??
        const FlowMonthSummary(
          expenseCents: 0,
          incomeCents: 0,
          expenseFlowCents: 0,
          incomeFlowCents: 0,
        );
    final FlowKind kind = _tab == _FlowTab.expense
        ? FlowKind.expense
        : FlowKind.income;
    final FlowWeekSummary week = snapshot?.weekOf(kind) ??
        FlowWeekSummary(kind: kind, cents: List<int>.filled(7, 0));
    final List<FlowDayGroup> days =
        snapshot?.daysOf(kind) ?? const <FlowDayGroup>[];
    // 分类 / 账户名只读快照，供日卡片显示；历史单据的 id 不因分类隐藏或
    // 账户软删而改写，查不到名字由组件回退成占位文案。
    final Map<int, String> categoryNames = <int, String>{
      for (final CategoryRecord c
          in context.watch<CategoryController>().all)
        if (c.id != null) c.id!: c.name,
    };
    final Map<int, String> accountNames = <int, String>{
      for (final AccountRecord a in context.watch<AccountController>().all)
        if (a.id != null) a.id!: a.name,
    };

    return AppPageScaffold(
      showAppBar: false,
      padding: const EdgeInsets.fromLTRB(
        0,
        AppSpacingSpec.gapXs,
        0,
        AppLayout.pageBottom,
      ),
      floating: AppFloatButton(
        label: '记一笔',
        actions: <AppFloatAction>[
          AppFloatAction(
            label: '记支出',
            icon: AppIcons.entry,
            onPressed: () => unawaited(_addExpense()),
          ),
          AppFloatAction(
            label: '记收入',
            icon: AppIcons.add,
            onPressed: () => unawaited(_addIncome()),
          ),
        ],
        disclosure: AppDisclosure(
          activeKeys: _expanded,
          onChanged: (Set<String> keys) => setState(() => _expanded = keys),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const AppPageHeader(_kPageTitle,
              // subtitle: _kPageSubtitle
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          // 风景图 Hero：与账户页同一套 AppSceneryFrame，换图只改 byHero。
          AppSceneryFrame(
            asset: HeroBackgrounds.of('entry'),
            child: FlowHero(month: month, kind: kind),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          // 差额非 0 只提示核对、不自动改数（F12）。
          // if (snapshot != null &&
          //     (month.expenseGap != 0 || month.incomeGap != 0))
          //   Padding(
          //     padding: const EdgeInsets.symmetric(
          //       horizontal: AppSpacingSpec.gapMd,
          //       vertical: AppSpacingSpec.gapXs,
          //     ),
          //     child: Text(
          //       '单据拆解与流水合计不一致'
          //       '（支出差 ${MoneyFormat.yuan(Money.toYuan(month.expenseGap))}、'
          //       '收入差 ${MoneyFormat.yuan(Money.toYuan(month.incomeGap))}），'
          //       '请核对；软件不自动改数。',
          //       style: Theme.of(context).textTheme.bodySmall?.copyWith(
          //             color: context.tokens.warning,
          //           ),
          //     ),
          //   ),
          // 与资债页同一条分段行：支出 / 收入，切换只换下面两块视图。
          AppSegmentTabs<_FlowTab>(
            options: const <AppSegmentOption<_FlowTab>>[
              AppSegmentOption<_FlowTab>(value: _FlowTab.expense, label: '支出'),
              AppSegmentOption<_FlowTab>(value: _FlowTab.income, label: '收入'),
            ],
            selected: _tab,
            onChanged: (_FlowTab v) => setState(() => _tab = v),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          FlowWeekChart(kind: kind, values: week.values, total: week.total),
          const SizedBox(height: AppSpacingSpec.gapSm),
          if (snapshot == null || days.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacingSpec.gapXl),
              child: AppEmpty(
                icon: AppIcons.entry,
                message: _kEmptyTitle,
                description: _kEmptyDescription,
              ),
            )
          else
            FlowDayList(
              days: days,
              categoryNames: categoryNames,
              accountNames: accountNames,
              onDelete: (FlowRecord r) => unawaited(_deleteRecord(r)),
              onSettle: (FlowRecord r) => unawaited(_settleReimbursement(r)),
            ),
        ],
      ),
    );
  }
}

/// 删除确认弹层（抽象公共组件 ConfirmSheetContent 的一次业务装配）。
Future<void> showFlowDeleteSheet(
  BuildContext context,
  int recordId,
  String label,
) async {
  await AppSheetShell.show<void>(
      context,
      header: const SheetHeader(
        title: '删除记录',
        centered: true,
        leading: SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '删除这笔记录？',
        description: '$label。删除后账户余额会回到记这笔之前，'
            '对应的出账 / 入账记录一并删除，不可恢复。',
        secondaryLabel: '再想想',
        primaryLabel: '确认删除',
        footnote: '删除不写冲正流水、不进回收站；改错了重新记一笔即可。',
        onPrimaryAsync: () =>
            context.read<FlowWriteController>().deleteRecord(recordId),
      ),
  );
}

/// 报销销账确认弹层（同一抽象公共组件的另一处装配）。
Future<void> showFlowReimburseSheet(
  BuildContext context,
  int recordId,
  int accountId,
) async {
  await AppSheetShell.show<void>(
      context,
      header: const SheetHeader(
        title: '报销到账',
        centered: true,
        leading: SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '这笔支出已报销？',
        description: '按整笔销账，冲减留痕不计入收入统计；'
            '资金回账请在账户侧登记，靠记录对齐。',
        secondaryLabel: '再想想',
        primaryLabel: '确认销账',
        onPrimaryAsync: () async {
          await context.read<FlowReimburseService>().settleReimbursement(
                expenseRecordId: recordId,
                accountId: accountId,
              );
        },
      ),
  );
}
