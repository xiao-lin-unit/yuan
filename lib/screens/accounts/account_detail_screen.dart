import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppEmpty, AppFilterChip, AppProgress, AppSceneryFrame;

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_registry.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_shared.dart';
import 'package:yuan/service/account/savings_account_controller.dart';
import 'package:yuan/styles/hero_backgrounds.dart';
import 'package:yuan/styles/theme_tokens.dart' show AppLayout;
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/components/function/app_detail_page.dart';
import 'package:yuan/components/function/app_function_grid.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/function/app_paginator.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/screens/accounts/widgets/account_sheets.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/app_typography.dart';

// ── 页面私有内容 ─────────────────────────────────────────────────
const String _kNotFoundTitle = '账户不存在';
const String _kNotFoundBody = '该账户可能已被归档或删除。';
const String _kLoading = '正在加载流水记录…';
const String _kLedgerTitle = '出入流水';
const String _kNoEntry =
    '暂无流水记录。记账、转账、还款或额度校准后将在此显示。';
const String _kFilterEmpty = '该筛选下暂无流水记录，切回「全部」查看其它记录。';
const double _kChipGap = AppSpacingSpec.gapXs;

/// 流水方向标签：只按 [AccountDirection] 过滤，不涉及账户类别、
/// 不涉及金额计算。形态与账户首页的类型快筛一致。
enum _EntryFilter { all, outbound, inbound }

String _entryFilterLabel(_EntryFilter f) => switch (f) {
      _EntryFilter.all => '全部',
      _EntryFilter.outbound => '出账',
      _EntryFilter.inbound => '入账',
    };

IconData _entryFilterIcon(_EntryFilter f) => switch (f) {
      _EntryFilter.all => AppIcons.ledger,
      _EntryFilter.outbound => AppIcons.category,
      _EntryFilter.inbound => AppIcons.salary,
    };

AccountDirection? _directionOf(_EntryFilter f) => switch (f) {
      _EntryFilter.all => null,
      _EntryFilter.outbound => AccountDirection.outbound,
      _EntryFilter.inbound => AccountDirection.inbound,
    };

/// 账户明细页：二级功能页，用公共 [AppDetailPage]（**有标题、有返回**），
/// 与首页 [AccountsScreen] 的 [AppHomePage]（无标题无返回）明确分开。
/// 资产 / 负债详情页以后复用同一个 [AppDetailPage]，不再各写一套外壳。
///
/// ── 结构嵌套 ────────────────────────────────────────────────────
/// ```
/// AppShell（唯一 Scaffold）
///  └ AppDetailPage  ← 公共外部框架：头 / 主体 / 右下角悬浮三处位置
///     └ AppPageScaffold（骨架：固定头 → 滚动主体 → 悬浮层）
///        ├ header: AppDetailHeader  返回 / 标题 / 编辑·删除（固定）
///        ├ child:  Column           ← 主体，本页自己填
///        │   ├ AppSummaryHero       余额 或 已用额度（口径提示收进小 ⓘ）
///        │   ├ AppFunctionGrid      ★ 操作下移到对应账户明细页，首屏横排
///        │   ├ AppInfoGrid          账户类型 / 计入总资产 / 关联还款 / 备注
///        │   └ AppFunctionSection → AppStatBar + AppLedgerList
///        └ （无 floating：功能已平铺，不再用右下悬浮展开列）
/// ```
///
/// 【动态状态，工作逻辑写清楚】
///   1. initState 调 `catalog.loadDetail(id)`：同步段在第一次 build
///      之前就把 loading 标记置好，异步读完后由共享账本通知重建；
///   2. **分页 / 方向标签 / 总条数 / 总页数的唯一真源在
///      `AccountController`**，本页用 `context.watch` 读，不持有副本；
///   3. 写操作由两个业务处理器落库后调 `catalog.refresh()`，本页自动
///      重建（刷新后回到第 1 页，新流水排在最前）；
///   4. 流水按**交易时间**（不是录入时间）分组，见附录 C。
///
/// 【真分页】DAO 层 LIMIT/OFFSET 只取当前 10 条，内存里永远不会有
/// 几万条记录对象，也不会为它们建 widget；总条数用 COUNT 查。
/// 页面只负责把 `AppPaginator` 的点击转给 Controller。
///
/// 【两类账户的分开处理】悬浮按钮、统计口径按 `account.kind` 分成
/// 两条路径：储蓄类走 SavingsAccountController，信用卡走
/// CreditCardAccountController，不复用对方的逻辑。
/// **逐笔流水行的金额符号不按卡类型分**：视觉锚点统一是「剩余可用金额」，
/// 见 MoneyFormat.signed 注释。
class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final int accountId;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  final DateFormat _dayFormat = DateFormat('M月d日 · E', 'zh_CN');

  /// 【为什么需要这个方法】从 A 账户明细直接跳到 B 账户时，GoRoute
  /// 可能复用同一个 State 实例。共享账本的分页状态是全局的，不重置
  /// 会把上一个账户的页码 / 方向标签带过来。只在 id 真变化时重新加载
  /// （loadDetail 默认回到第 1 页 / 全部标签），同步段不通知，安全。
  @override
  void didUpdateWidget(AccountDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId) {
      unawaited(context.read<AccountController>().loadDetail(widget.accountId));
    }
  }

  @override
  void initState() {
    super.initState();
    // 【为什么可以直接在这里调，不需要 addPostFrameCallback / microtask】
    // loadDetail 的同步段（置 _detailLoading / _detailAccountId）跑在第一次
    // build 之前，build 用 context.watch 读到的就是「加载中」；Controller
    // 不在同步段 notifyListeners，所以不会触发「build 阶段 markNeedsBuild」。
    // 完整工作逻辑见 AccountController.loadDetail 的注释。
    unawaited(context.read<AccountController>().loadDetail(widget.accountId));
  }

  @override
  Widget build(BuildContext context) {
    final AccountController catalog = context.watch<AccountController>();
    final SavingsAccountController savings =
        context.read<SavingsAccountController>();
    final CreditCardAccountController credit =
        context.read<CreditCardAccountController>();
    final AccountRecord? account = catalog.byId(widget.accountId);

    if (account == null) {
      // 「参数控制」形态：只传 title，公共框架自动补默认返回按钮。
      return AppDetailPage(
        title: _kNotFoundTitle,
        brandHeader: true,
        child: const AppEmpty(
          icon: AppIcons.warning,
          message: _kNotFoundTitle,
          description: _kNotFoundBody,
        ),
      );
    }

    // 类别专属内容只有一个分派点；骨架不再写任何 kind 判断。
    final AccountDetailSections sections =
        AccountDetailRegistry.of(account.kind);
    final AccountDetailContext detailCtx = AccountDetailContext(
      catalog: catalog,
      savings: savings,
      credit: credit,
      account: account,
      summary: catalog.detailSummary,
    );

    return AppDetailPage(
      // 「内容控制」形态：直接传 AppDetailHeader 组件，品牌色在这里开。
      header: AppDetailHeader(
        title: account.name,
        branded: true,
        actions: <Widget>[
          IconButton(
            icon: const Icon(AppIcons.edit),
            tooltip: '编辑账户',
            onPressed: () => unawaited(
              switch (account.kind) {
                AccountKind.liquid => showLiquidAccountEditorSheet(
                    context, catalog: catalog, savings: savings,
                    account: account),
                AccountKind.investment => showInvestmentAccountEditorSheet(
                    context, catalog: catalog, savings: savings,
                    account: account),
                AccountKind.restricted => showRestrictedAccountEditorSheet(
                    context, catalog: catalog, savings: savings,
                    account: account),
                AccountKind.credit => showCreditAccountEditorSheet(
                    context, catalog: catalog, credit: credit,
                    account: account),
              },
            ),
          ),
          IconButton(
            icon: const Icon(AppIcons.trash),
            tooltip: '删除账户',
            onPressed: () => unawaited(
              showAccountDeleteSheet(
                context,
                catalog: catalog,
                account: account,
              ),
            ),
          ),
        ],
      ),
      // 功能入口已上移到首屏横排格，右下角不再有悬浮层，
      // 底部留白回到常规值，不必再为 FAB 让出一行。
      padding: const EdgeInsets.fromLTRB(
        0,
        AppLayout.pageTop,
        0,
        AppLayout.pageBottom,
      ),
      child: catalog.detailLoading ||
              catalog.detailAccountId != widget.accountId
          ? const AppProgress(circular: true, label: _kLoading)
          : _content(
              context,
              catalog,
              account,
              sections,
              detailCtx,
            ),
    );
  }

  Widget _content(
    BuildContext context,
    AccountController catalog,
    AccountRecord account,
    AccountDetailSections sections,
    AccountDetailContext detailCtx,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // ★ 留白按层级分配，不再一路 AppSpacingSpec.gapSm 等权排队：
        //   主角区 → 信息组：lg（同一块主信息里放松）
        //   信息组 → 流水区块：xl（两大区块之间最松）
        //   流水区块内部：md（组内收紧）
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          // 默认 'accountDetail' 为 null → 直接返回子组件，观感零变化；
          // 想给摘要卡也加图，改 hero_backgrounds.dart 那一项即可。
          child: AppSceneryFrame(
            asset: HeroBackgrounds.of('accountDetail'),
            child: sections.buildHero(context, detailCtx),
          ),
        ),
        const SizedBox(height: AppSpacingSpec.gapMd),
        // 功能入口：图标在上、文字在下，一行 5 个等分（参考基金详情页
        // 红框那一排「收益明细 / 持仓分析 / …」）。多于 5 项自动换行。
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: AppFunctionGrid(actions: sections.buildActions(context, detailCtx)),
        ),
        const SizedBox(height: AppSpacingSpec.gapLg),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: AppInfoGrid(
            items: sections.buildInfoItems(context, detailCtx),
            groupLabel: '账户信息',
          ),
        ),
        const SizedBox(height: AppSpacingSpec.gapXl),
        AppFunctionSection(
          title: _kLedgerTitle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 三格统计始终全量，不随分页 / 方向标签变化；
                // 标签与算式由类别 section 给，骨架不写 kind 判断。
                AppStatBar(items: sections.buildStatItems(context, detailCtx)),
                const SizedBox(height: AppSpacingSpec.gapMd),
                _entryFilterChips(catalog),
                const SizedBox(height: AppSpacingSpec.gapMd),
                ..._entryList(catalog, account, sections),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 按交易日期分组（附录 C）。当前页已由 DAO 按 occurred_at DESC 排好，
  /// LinkedHashMap 保持插入顺序，所以分组天然是从新到旧。
  ///
  /// 【逐笔金额符号全软件统一，不按卡类型分】一律 [MoneyFormat.signed]：
  /// 入账 +、出账 −。信用卡消费出账 −¥200.00、还款入账 +¥200.00，
  /// 储蓄类同理；`positive` 只用于取方向色（入账绿 / 出账红，国际标准）。
  ///
  /// 【信用卡的「变动后」文案用可用额度】DB 的 balance_after 是
  /// 该卡的**已用额度**累计值（AccountBalanceRule.credit），视觉锚点
  /// 是剩余可用金额，所以显示 `creditLimitAfter − balanceAfter`。
  ///
  /// 【为什么不用当前额度】额度会被「调整额度」改动；若用
  /// `account.creditLimit − balanceAfter`，调额前的旧流水会算出一个
  /// 当年根本不存在的数字。v7 起每笔流水自带时点快照
  /// `creditLimitAfter`（与 balanceAfter 同一事务写入），因此**精确还原
  /// 每一笔当时的可用额度**，与之后是否调过额度无关。
  /// 边界：v7 之前的历史流水迁移时按当时最近一次额度回填兜底；
  /// 额度为空 / 快照缺失时显示「—」，不伪装成 0（MoneyFormat.orDash）。
  List<AppLedgerGroupData> _groups(
    AccountRecord account,
    List<AccountEntryRecord> entries,
    AccountDetailSections sections,
  ) {
    final Map<String, List<AppLedgerRowData>> grouped =
        <String, List<AppLedgerRowData>>{};
    for (final AccountEntryRecord e in entries) {
      final String label = _dayFormat.format(e.occurredAt);
      final String balanceLabel = sections.balanceLabel;
      final String balanceValue = sections.buildBalanceValue(e);
      grouped.putIfAbsent(label, () => <AppLedgerRowData>[]).add(
            AppLedgerRowData(
              title: e.note.isEmpty ? e.entryType.label : e.note,
              subtitle: e.reason.isEmpty
                  ? '${e.entryType.label} · $balanceLabel $balanceValue'
                  : '${e.entryType.label} · ${e.reason}',
              amountText: MoneyFormat.signed(e.direction, e.amount),
              icon: accountEntryIcon(e.entryType),
              positive: e.direction == AccountDirection.inbound,
            ),
          );
    }
    return <AppLedgerGroupData>[
      for (final MapEntry<String, List<AppLedgerRowData>> e in grouped.entries)
        AppLedgerGroupData(dateLabel: e.key, rows: e.value),
    ];
  }

  /// 方向标签：与账户首页、资债页共用同一个 [AppFilterChip]，
  /// 外观仍是本页原来那套 ChoiceChip（32dp / 10dp 圆角 / 无描边），
  /// 选中色统一为主题色高对比组合；本页不写任何颜色 / 圆角 / 字阶。
  /// 条数取共享账本的 COUNT 结果，不是当前页的 10 条。
  Widget _entryFilterChips(AccountController catalog) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < _EntryFilter.values.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: _kChipGap),
              _entryChip(
                catalog,
                _EntryFilter.values[i],
                _countOf(catalog, _EntryFilter.values[i]),
              ),
            ],
          ],
        ),
      );

  Widget _entryChip(AccountController catalog, _EntryFilter f, int count) =>
      AppFilterChip(
        icon: _entryFilterIcon(f),
        label: _entryFilterLabel(f),
        count: count,
        selected: catalog.detailDirection == _directionOf(f),
        onSelected: () => _selectEntryFilter(catalog, f),
      );

  static int _countOf(AccountController catalog, _EntryFilter f) =>
      switch (f) {
        _EntryFilter.all => catalog.detailTotalAll,
        _EntryFilter.outbound => catalog.detailTotalOutbound,
        _EntryFilter.inbound => catalog.detailTotalInbound,
      };

  /// 切标签交给 Controller：它会在 SQL 层按方向重算总条数 / 总页数，
  /// 并回到第 1 页。页面不 setState、不持有筛选状态。
  void _selectEntryFilter(AccountController catalog, _EntryFilter f) {
    unawaited(catalog.setDetailDirection(_directionOf(f)));
  }

  /// 当前页列表 + 分页条。数据在 DAO 层就已经是「第 N 页的 10 条」，
  /// 这里只负责渲染，不做任何截断。
  List<Widget> _entryList(
    AccountController catalog,
    AccountRecord account,
    AccountDetailSections sections,
  ) {
    final List<AccountEntryRecord> pageRows = catalog.detailEntries;
    if (catalog.detailTotal == 0) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapLg),
          child: Text(
            catalog.detailDirection == null ? _kNoEntry : _kFilterEmpty,
            style: context.appText.caption,
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }
    return <Widget>[
      if (pageRows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapLg),
          child: Text(
            _kFilterEmpty,
            style: context.appText.caption,
            textAlign: TextAlign.center,
          ),
        )
      else
        AppLedgerList(groups: _groups(account, pageRows, sections)),
      const SizedBox(height: AppSpacingSpec.gapSm),
      AppPaginator(
        page: catalog.detailPage,
        pageCount: catalog.detailPageCount,
        total: catalog.detailTotal,
        pageSize: catalog.detailPageSize,
        onPageChanged: (int p) => unawaited(catalog.goToDetailPage(p)),
      ),
    ];
  }
}

