import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show
        AppEmpty,
        AppSceneryFrame,
        AppFilterChip,
        AppGroupHeader,
        AppMetricCard,
        AppMetricItem,
        AppNoteCard,
        AppNoteItem,
        AppPageHeader,
        AppSearchInput;

import '../../database/account/account_record.dart';
import '../../service/account_controller.dart';
import '../../service/credit_card_account_controller.dart';
import '../../service/savings_account_controller.dart';
import '../../styles/hero_backgrounds.dart';
import '../../styles/theme_tokens.dart';
import '../../utils/money_format.dart';
import '../commons/icons/app_icons.dart';
import '../commons/scaffold/app_page_scaffold.dart';
import 'widgets/account_card.dart';
import 'widgets/account_sheets.dart';

// ── 页面私有常量：只留文案，样式全部由 components/data/ 新组件接管 ──

// ── 页面私有文案（官方书面语；样式一律走全局层）─────────────────
const String _kSearchHint = '搜索账户名称、类型或备注';
const String _kSearchGroup = '搜索结果';
const String _kArchivedSection = '已归档账户';
const String _kEmptyTitle = '还没有添加账户';
const String _kEmptyDescription =
    '把银行卡、现金、微信零钱放进来，随时看清现在能花多少钱。';
const String _kSearchEmptyTitle = '没找到匹配的账户';
const String _kSearchEmptyDescription = '换个关键词，或者点「全部」查看所有账户。';
const String _kFilterEmptyTitle = '这一类还没有账户';
const String _kFilterEmptyDescription = '点右上角 ＋ 新增，或切回「全部」查看其它账户。';
const String _kFootNote =
    '净资产 = 所有账户相加 − 欠银行的钱。房子、借进借出的钱记进来后会更完整。';
const String _kDragTip = '拖左侧手柄可调整顺序。';

// ── 3.6 看板的 2c 增量（A1 / A2 / A3）────────────────────────────
// A2（P0）：月末存一次数，之后改价 / 改口径都不改写历史。
// 清单原话是「改一行文案 + 一个跳转」，但跳转目标 8.1.4 归因还没做；
// 按 10.9「一个功能只在一个地方出现」，这里只写静态文案，不造第二个
// 入口、也不画一条还没数据的趋势图。
const String _kTrendNote = '每月末存一次数，历史不会被改价或改口径影响。';
// A3（3.8 / 13.1 / 13.12）：账本永远是名义金额。
const String _kNominalNote = '账本记的是当时填下的金额，不会自动换算。';
// A1（3.6 两行）属情境设计：月收入、必须花的钱是 8.2 / 13.2 的推算
// 参数，结果只在情境设计里出，不在账户 / 资债页摆「—」占位槽位。
const String _kReminderDisclaimer = '估算，按你填的日利率粗算，以账单为准。';

/// 类型快筛标签。**只按账户类型分**，不含原型的「常用」：
/// 本轮需求只覆盖类型快筛，「常用」的排序规则（手动置顶 or 按使用频率）
/// 还没定，先不做半截功能；规则确定后该加的字段正常加。
enum _AccountFilter { all, liquid, credit, restricted, investment }

/// 可折叠的段。段键只用于记录「哪几段被收起」，不写库、不跨页面。
enum _AccountGroup { liquid, credit, restricted, investment, archived, search }

AccountKind? _kindOf(_AccountFilter f) => switch (f) {
      _AccountFilter.all => null,
      _AccountFilter.liquid => AccountKind.liquid,
      _AccountFilter.credit => AccountKind.credit,
      _AccountFilter.restricted => AccountKind.restricted,
      _AccountFilter.investment => AccountKind.investment,
    };

_AccountGroup _groupOf(AccountKind kind) => switch (kind) {
      AccountKind.liquid => _AccountGroup.liquid,
      AccountKind.credit => _AccountGroup.credit,
      AccountKind.restricted => _AccountGroup.restricted,
      AccountKind.investment => _AccountGroup.investment,
    };

String _filterLabel(_AccountFilter f) => switch (f) {
      _AccountFilter.all => '全部',
      _AccountFilter.liquid => '流动资金',
      _AccountFilter.credit => '信用卡',
      _AccountFilter.restricted => '其他资金',
      _AccountFilter.investment => '投资'
    };

IconData _filterIcon(_AccountFilter f) => switch (f) {
      _AccountFilter.all => AppIcons.accounts,
      _AccountFilter.liquid => AppIcons.accountCash,
      _AccountFilter.credit => AppIcons.accountCreditCard,
      _AccountFilter.restricted => AppIcons.locked,
      _AccountFilter.investment => AppIcons.accountCash,
    };

/// 【账户】= 底导直接打开的 5 个 Home 页之一。
///
/// ── 展示层（本轮全部换用 components/data/ 新组件）────────────────
/// ```
/// AppShell（全局唯一 Scaffold + 断点导航 + 键盘根开关）
///  └ AppPageScaffold（项目约束下的纯内容骨架，不建第二层 Scaffold）
///     └ Column（滚动）
///        ├ AppPageHeader        标题 + 右上角 ＋
///        ├ AppMetricCard        大数字主卡（按筛选切换口径）
///        ├ AppNoteCard          还款提醒（无数据时自动不渲染）
///        ├ AppSearchInput       搜索
///        ├ AppFilterChip × 5    类型快筛
///        ├ AppEmpty             空态
///        ├ AppGroupHeader + AccountCard(AppRowTile) × N
///        └ AppNoteCard          底部口径说明
/// ```
/// 视觉语言：中性 surfaceContainerLow 卡面、1dp outlineVariant 发丝线、
/// 8 点网格、无渐变徽章、无彩色装饰线；颜色只从 ColorScheme 角色色取，
/// 换 8 套主题 / 切明暗自动跟随。
///
/// ── 本页的动态逻辑（4 处状态 + 1 处写操作，本轮一行未改）──────────
/// ① 数据源：`context.watch<AccountController>()` 内存快照，页面不查库；
/// ② 筛选：点 chip → `_selectFilter` → setState → `scoped` 按 kind 过滤；
///    顶部主卡与分组头合计都用 `controller.statsFor(scoped)`，上下同源；
/// ③ 搜索：输入 → setState 存关键词 → 按名称 / 形态 / 备注 / 副标题匹配；
///    搜索时强制展开全部、合并成「搜索结果」一段；
/// ④ 折叠：点分组头 → `_toggleGroup` 增删 `_collapsed` 段键，不写库；
/// ⑤ 拖拽提交：ReorderableListView 的 oldIndex/newIndex → 段内 ids 重排
///    → `AccountController.reorder(ids)` → 单事务批量写 sort_order → reload。
///
/// ── 边界行为 ────────────────────────────────────────────────────
/// · 统计不受搜索词影响，只按类型筛选后的全量算；列表才受关键词影响；
/// · 某一段 0 个账户 → 不渲染该段；全部无结果 → AppEmpty；
/// · 切换筛选不清空折叠集合；归档段始终排在最后、只受搜索词影响。
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  // ── 动态状态：只有这 4 个字段，全部在 build 里一次性消费 ──────────
  _AccountFilter _filter = _AccountFilter.all;
  String _keyword = '';
  final Set<_AccountGroup> _collapsed = <_AccountGroup>{};
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _selectFilter(_AccountFilter f) => setState(() {
    _filter = f;
  });

  void _clearSearch() {
    _search.clear();
    setState(() => _keyword = '');
  }

  /// Set.remove 返回「原来有没有」；没有就加入，实现一次点击切换。
  void _toggleGroup(_AccountGroup key) => setState(() {
        if (!_collapsed.remove(key)) _collapsed.add(key);
      });

  static bool _matches(AccountRecord r, String kw) {
    if (kw.isEmpty) return true;
    return '${r.name} ${r.type.label} ${r.note} ${r.subtitle}'
        .toLowerCase()
        .contains(kw);
  }

  @override
  Widget build(BuildContext context) {
    final AccountController controller = context.watch<AccountController>();
    // ── 数据计算：沿用原版口径；只换下面「画什么」────────────────
    // AccountController 暴露的是 all / archived，不是 accounts；
    // active 必须同时排除已删除与已归档，archived 走 controller.archived
    // （它已经排除已删除记录），保持与改造前一致的统计范围。
    final List<AccountRecord> active = controller.all
        .where((AccountRecord r) => !r.isDeleted && !r.archived)
        .toList(growable: false);
    final List<AccountRecord> archived = controller.archived;
    final String kw = _keyword.trim().toLowerCase();
    final bool searching = kw.isNotEmpty;

    final AccountKind? kind = _kindOf(_filter);
    final List<AccountRecord> scoped = kind == null
        ? active
        : active
            .where((AccountRecord r) => r.kind == kind)
            .toList(growable: false);

    final List<AccountRecord> visible = searching
        ? scoped
            .where((AccountRecord r) => _matches(r, kw))
            .toList(growable: false)
        : scoped;
    final List<AccountRecord> visibleArchived = searching
        ? archived
            .where((AccountRecord r) => _matches(r, kw))
            .toList(growable: false)
        : archived;

    final AccountStats stats = controller.statsFor(scoped);
    final bool nothingAtAll = active.isEmpty && archived.isEmpty;
    final bool nothingShown = visible.isEmpty && visibleArchived.isEmpty;
    final ThemeData theme = Theme.of(context);

    return AppPageScaffold(
      showAppBar: false,
      padding: const EdgeInsets.fromLTRB(
        0,
        AppSpacing.xs,
        0,
        AppLayout.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppPageHeader(
            '账户',
            subtitle: '一张表看清所有账户',
            actions: <Widget>[
              IconButton(
                icon: const Icon(AppIcons.accountAdd),
                tooltip: '添加账户',
                onPressed: () =>
                    unawaited(_addAccount(context, controller)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          // Hero 风景图：内部 AppMetricCard 一行未改，靠子树 ColorScheme
          // 覆盖让卡面透明、文字固定白；图片缺失时自动回退深色底。
          // 换图只改 lib/styles/hero_backgrounds.dart 的 'accounts' 一项。
          AppSceneryFrame(
            asset: HeroBackgrounds.of('accounts'),
            child: _heroFor(context, stats, scoped),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppNoteCard(
            title: '还款提醒',
            icon: Icons.schedule_outlined,
            accent: theme.colorScheme.tertiary,
            items: _reminderItems(controller.upcomingRepayments(DateTime.now())),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppSearchInput(
            controller: _search,
            hint: _kSearchHint,
            onChanged: (String v) => setState(() => _keyword = v),
            onClear: _keyword.isEmpty ? null : _clearSearch,
          ),
          const SizedBox(height: AppSpacing.xs),
          _filterChips(active),
          const SizedBox(height: AppSpacing.sm),
          if (nothingAtAll)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xl),
              child: AppEmpty(
                icon: AppIcons.accountAdd,
                message: _kEmptyTitle,
                description: _kEmptyDescription,
              ),
            )
          else if (nothingShown)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: AppEmpty(
                icon: searching ? AppIcons.search : AppIcons.accounts,
                message: searching ? _kSearchEmptyTitle : _kFilterEmptyTitle,
                description: searching
                    ? _kSearchEmptyDescription
                    : _kFilterEmptyDescription,
              ),
            )
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                0,
              ),
              child: Text(
                _kDragTip,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            ..._groups(
              context,
              controller,
              visible,
              visibleArchived,
              searching,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppNoteCard(
            title: '再看看',
            items: _boardNotes(MoneyFormat.yuan0(controller.netWorthSoFar)),
          ),
        ],
      ),
    );
  }

  /// 顶部主卡：同一张 [AppMetricCard]，按筛选标签换 label / 数字 /
  /// 口径说明。accent 只取 ColorScheme 角色色，换主题 / 切明暗自动重算。
  Widget _heroFor(
    BuildContext context,
    AccountStats stats,
    List<AccountRecord> scoped,
  ) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double availableCredit = scoped
        .where((AccountRecord r) => r.kind == AccountKind.credit)
        .fold<double>(
          0,
          (double v, AccountRecord r) => v + (r.availableCredit ?? 0),
        );

    return switch (_filter) {
      _AccountFilter.all => AppMetricCard(
          label: '能花的钱',
          value: MoneyFormat.yuan0(stats.spendable),
          caption: '你当前可支配金额。',
          detail: '共 ${stats.accountCount} 个账户。',
          metrics: <AppMetricItem>[
            AppMetricItem('欠银行的钱', MoneyFormat.yuan0(stats.owedToBank)),
            AppMetricItem('动不了的钱', MoneyFormat.yuan0(stats.restrictedTotal)),
          ],
        ),
      _AccountFilter.liquid => AppMetricCard(
          label: '流动资金账户',
          value: MoneyFormat.yuan0(stats.spendable),
          caption: '可自由支配的资金。',
          metrics: <AppMetricItem>[
            AppMetricItem('账户数', '${stats.accountCount} 个'),
            const AppMetricItem('计入', '可用余额'),
          ],
        ),
      _AccountFilter.credit => AppMetricCard(
          label: '信用卡账户',
          value: MoneyFormat.yuan0(stats.owedToBank),
          caption: '先消费后还款，这部分属于欠款。',
          accent: cs.error,
          metrics: <AppMetricItem>[
            AppMetricItem('可用额度', MoneyFormat.yuan0(availableCredit)),
            AppMetricItem('卡片数', '${stats.creditCount} 张'),
          ],
        ),
      _AccountFilter.restricted => AppMetricCard(
          label: '其他资金账户',
          value: MoneyFormat.yuan0(stats.restrictedTotal),
          caption: '有特定用途，不计入可用余额。',
          accent: cs.tertiary,
          metrics: <AppMetricItem>[
            AppMetricItem('账户数', '${stats.accountCount} 个'),
            const AppMetricItem('这笔钱', '算进总账'),
          ],
        ),
      // 契-7：K4 投资账户单列，只显示剩余可用额；股票市值由资产侧算。
      _AccountFilter.investment => AppMetricCard(
          label: '投资账户',
          value: MoneyFormat.yuan0(scoped
              .where((AccountRecord r) => r.kind == AccountKind.investment)
              .fold<double>(0, (double v, AccountRecord r) => v + r.balance)),
          caption: '券商资金账户里的钱，可转出到储蓄卡。',
          metrics: <AppMetricItem>[
            AppMetricItem(
              '账户数',
              '${scoped.where((AccountRecord r) => r.kind == AccountKind.investment).length} 个',
            ),
            const AppMetricItem('股票市值', '资产侧'),
          ],
        ),
    };
  }

  /// 类型快筛：横向一排，多出屏幕可横滑。选中态、圆角、描边全部由
  /// [AppFilterChip] 从 ColorScheme 角色色计算，本页不写任何颜色。
  Widget _filterChips(List<AccountRecord> active) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < _AccountFilter.values.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: AppSpacing.xs),
              _filterChip(_AccountFilter.values[i], _countFor(active, i)),
            ],
          ],
        ),
      );

  Widget _filterChip(_AccountFilter f, int count) => AppFilterChip(
        icon: _filterIcon(f),
        label: _filterLabel(f),
        count: count,
        selected: _filter == f,
        onSelected: () => _selectFilter(f),
      );

  static int _countFor(List<AccountRecord> active, int index) {
    final AccountKind? kind = _kindOf(_AccountFilter.values[index]);
    if (kind == null) return active.length;
    return active.where((AccountRecord r) => r.kind == kind).length;
  }

  /// 分组装配。搜索时合并成一段；否则「全部」按三类分三段，
  /// 选中某类只出一段；归档段永远排最后。
  List<Widget> _groups(
    BuildContext context,
    AccountController controller,
    List<AccountRecord> visible,
    List<AccountRecord> archived,
    bool searching,
  ) {
    final List<Widget> out = <Widget>[];
    if (searching) {
      out.add(
        _group(
          context,
          controller,
          _AccountGroup.search,
          _kSearchGroup,
          visible,
          forceExpanded: true,
          draggable: false,
        ),
      );
    } else if (_filter == _AccountFilter.all) {
      for (final AccountKind kind in AccountKind.values) {
        out.add(
          _group(
            context,
            controller,
            _groupOf(kind),
            kind.label,
            visible
                .where((AccountRecord r) => r.kind == kind)
                .toList(growable: false),
            forceExpanded: false,
            draggable: true,
          ),
        );
      }
    } else {
      final AccountKind kind = _kindOf(_filter)!;
      out.add(
        _group(
          context,
          controller,
          _groupOf(kind),
          kind.label,
          visible,
          forceExpanded: false,
          draggable: true,
        ),
      );
    }
    if (archived.isNotEmpty) {
      out.add(
        _group(
          context,
          controller,
          _AccountGroup.archived,
          _kArchivedSection,
          archived,
          forceExpanded: searching,
          draggable: !searching,
        ),
      );
    }
    return out;
  }

  /// 一段 = 可点标题行 +（未折叠时）卡片列表。
  /// 段内合计取 balance 之和：流动资金/受限是余额合计，信用卡是
  /// **已用额度合计**（两者在模型里是同一列，口径见 AccountRecord.balance）。
  Widget _group(
    BuildContext context,
    AccountController controller,
    _AccountGroup key,
    String label,
    List<AccountRecord> rows, {
    required bool forceExpanded,
    required bool draggable,
  }) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final bool collapsed = !forceExpanded && _collapsed.contains(key);
    final double sum = rows.fold<double>(
      0,
      (double v, AccountRecord r) => v + r.balance,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppGroupHeader(
          label: label,
          count: rows.length,
          sumText: MoneyFormat.yuan0(sum),
          collapsed: collapsed,
          onToggle: () => _toggleGroup(key),
        ),
        if (!collapsed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            // 与分类页 _buildList 同一套写法：页壳 AppPageScaffold 已经有
            // SingleChildScrollView，这里 shrinkWrap + 禁止自身滚动，
            // 把滚动手势交给外层唯一一处；拖柄用显式 index 绑定，
            // 不用默认长按整卡（会和卡片的点击进详情抢手势）。
            //
            // 【下标与提交，工作逻辑 4 步】
            //   ① itemBuilder 的 i 是**这一段内**的下标，ReorderableListView
            //      只认识自己的 itemCount，所以 dragIndex 传 i；
            //   ② 回调的 newIndex 是「插入位置」，向下拖时要减 1 才是
            //      目标下标（与分类页 onReorderItem 完全一致）；
            //   ③ ids 只收这一段的账户，按新顺序排好后交给
            //      AccountController.reorder；它把其它账户留在原槽位；
            //   ④ reorder 落库 → load() → notifyListeners → 本页重建。
            // 【边界】draggable=false（搜索结果 / 搜索时的归档段）只是
            // 不渲染拖柄，列表仍走同一条渲染路径，没有隐藏的第二种模式；
            // 跨类别的临时搜索结果本来也没有稳定的排序语义。
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: rows.length,
              onReorderItem: (int oldIndex, int newIndex) async {
                final List<int> ids = rows
                    .map((AccountRecord r) => r.id)
                    .whereType<int>()
                    .toList();
                int target = newIndex;
                if (target > oldIndex) target -= 1;
                final int moved = ids.removeAt(oldIndex);
                ids.insert(target, moved);
                await controller.reorder(ids);
              },
              itemBuilder: (BuildContext context, int i) => AccountCard(
                // ReorderableListView 要求每个 child 有稳定 key。
                key: ValueKey<int>(rows[i].id ?? i),
                account: rows[i],
                index: i,
                dragIndex: draggable ? i : null,
                onTap: () => unawaited(
                  context.push('/accounts/detail/${rows[i].id}'),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 新增两步：先用 ⑤ CategorySheetContent 选类型，
  /// 再用 ① FormSheetContent 填表。**顺序两个弹层，不是弹窗套弹窗**。
  /// 关闭类型选择（返回 null）就什么都不做。
  ///
  /// 【分派说明】共享账本 `controller` 只负责查询与重名校验；真正落库
  /// 由表单按所选类别交给 SavingsAccountController 或
  /// CreditCardAccountController，页面不碰资金方向逻辑。
  Future<void> _addAccount(
    BuildContext context,
    AccountController controller,
  ) async {
    final AccountKind? kind = await showAccountKindPicker(context);
    if (kind == null || !context.mounted) return;
    await showAccountEditorSheet(
      context,
      catalog: controller,
      savings: context.read<SavingsAccountController>(),
      credit: context.read<CreditCardAccountController>(),
      kind: kind,
    );
  }
}

/// 还款提醒 → [AppNoteItem] 列表（纯数据装配，不画 UI）。
/// 文案口径与原版一致：估算利息只在用户填了日利率时出现，并附免责说明。
List<AppNoteItem> _reminderItems(List<RepaymentReminder> reminders) {
  return <AppNoteItem>[
    for (final RepaymentReminder r in reminders)
      AppNoteItem(
        r.daysLeft == 0
            ? '${r.cardName} · 今天'
            : '${r.cardName} · 还有 ${r.daysLeft} 天',
        () {
          final double? estimate = r.estimatedMonthlyInterest;
          final String tail = estimate == null
              ? '全额还清没有利息。'
              : '只还最低约 ${MoneyFormat.yuan0(r.minimumPayment)}，'
                  '下个月大约会多出 ${MoneyFormat.yuan0(estimate)} 利息。'
                  '$_kReminderDisclaimer';
          return '要还 ${MoneyFormat.yuan0(r.amount)}，'
              '将从「${r.sourceName}」扣款。$tail';
        }(),
      ),
  ];
}

/// 底部口径说明 → [AppNoteItem] 列表。
/// 原来三条都是「短标签 + ⓘ 点开弹框」，现在直接列说明文字，
/// 去掉装饰性图标与二次点击，一屏读完。
List<AppNoteItem> _boardNotes(String netWorthText) => <AppNoteItem>[
      AppNoteItem('趋势口径', _kTrendNote),
      AppNoteItem('名义金额', _kNominalNote),
      AppNoteItem('总账说明', '$_kFootNote\n目前按账户算：$netWorthText'),
    ];
