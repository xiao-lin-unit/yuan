import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show
        AppEmpty,
        AppErrorText,
        AppFeedback,
        AppFilterChip,
        AppGroupHeader,
        AppMetricCard,
        AppMetricItem,
        AppNoteCard,
        AppNoteItem,
        AppPageHeader,
        AppProgress,
        AppSceneryFrame,
        AppSearchInput;

import '../../database/ledger/az_math.dart';
import '../../database/ledger/az_record.dart';
import '../../database/ledger/az_schema.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/scaffold/app_page_scaffold.dart';
import 'package:yuan/service/account/account_controller.dart';
import '../../service/ledger/az_controller.dart';
import '../../styles/hero_backgrounds.dart';
import '../../styles/theme_tokens.dart';
import '../../utils/money_format.dart';
import 'az_sheets.dart';
import 'widgets/az_cards.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 页面私有文案（样式一律走全局层，与账户页同一套）─────────────
const String _kSearchHint = '搜索名称、类型或说明';
const String _kSearchGroup = '搜索结果';
const String _kArchivedSection = '已归档资产';
const String _kEmptyTitle = '还没有添加记录';
const String _kEmptyDescription =
    '点右上角 ＋ 新增，把房子、股票、借进借出的钱都记进来。';
const String _kSearchEmptyTitle = '没找到匹配的记录';
const String _kSearchEmptyDescription = '换个关键词，或者点「全部」查看其它类型组。';
const String _kFilterEmptyTitle = '这一组还没有记录';
const String _kFilterEmptyDescription = '点右上角 ＋ 新增，或切回「全部」查看其它类型组。';
const String _kMirrorTitle = '账户里的钱（只读）';

/// 资产 / 负债两本账。账户页没有这一维，是资债模块唯一保留的业务差异。
enum _AzTab { asset, liability }

/// 一行列表项所需的全部展示数据（主表行 + 所属类型 + 展示金额）。
/// 【所属模块】screens/ledger · 资债 Home
/// 【实现功能】把三级结构（类型组 → 类型 → 记录）展平成一段可拖拽列表，类型信息留在卡片副标题。
/// 【使用限制】不可变；amount 只用于展示，不写库；null 表示当前值尚不可算（如股票未填实时价）。
/// 【入参与结果】构造收 row / spec / amount；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方需保证 spec 来自 AzSchema 已登记类型。
class _AzRow {
  const _AzRow(this.row, this.spec, this.amount);

  final AzRecord row;
  final AzTypeSpec spec;
  final double? amount;
}

/// 一个可折叠段：与账户页 `_group` 的一对一等价物。
/// 【所属模块】screens/ledger · 资债 Home
/// 【实现功能】承载段键、段名、展平后的行与段内合计，供 AppGroupHeader 与 ReorderableListView 消费。
/// 【使用限制】不可变；total 由资产当前值 / 负债剩余待还本金累加，不含归档行，null 行按 0 计。
/// 【入参与结果】构造收 key / label / rows / total；派生 sum。
/// 【异常与调用方处理】不抛异常；rows 为空时调用方跳过渲染。
class _AzSection {
  const _AzSection({
    required this.key,
    required this.label,
    required this.rows,
    required this.total,
  });

  final String key;
  final String label;
  final List<_AzRow> rows;
  final double total;
}

/// 【资债】= 底导直接打开的 5 个 Home 页之一。
///
/// ── 展示层：逐层照搬账户页 AccountsScreen，不另造骨架 ──────────
/// ```
/// AppShell（全局唯一 Scaffold + 断点导航）
///  └ AppPageScaffold（纯内容骨架，不建第二层 Scaffold）
///     └ Column（滚动）
///        ├ AppPageHeader          标题 + 右上角 ＋
///        ├ AppSceneryFrame        全宽风景图
///        │   └ AppMetricCard      主数字 + 两格指标（账户页同一张卡）
///        ├ AppSegmentTabs         资产 / 负债（资债唯一的业务差异行）
///        ├ AppNoteCard            A1 / A2 只读镜像说明，整卡跳账户页
///        ├ AppSearchInput         搜索
///        ├ AppFilterChip × N      类型组快筛
///        ├ AppEmpty               空态 / 加载态
///        └ AppGroupHeader + ReorderableListView(AzEntryCard) × N
/// ```
/// 与账户页的差别只有两处业务必需项：**两本账切换**与**A1/A2 只读镜像**；
/// 页壳、主卡、提示卡、搜索框、快筛、分组头、拖拽排序全部同源。
///
/// ── 本页动态逻辑（与账户页同源的 5 处状态 + 1 处写操作）────────
/// ① 数据源：`context.watch<AzController>()` 内存快照，页面不查库；
/// ② 筛选：点 chip → setState → 只留该类型组；顶部统计不受筛选外搜索影响；
/// ③ 搜索：输入 → setState 存关键词 → 合并成「搜索结果」一段、强制展开；
/// ④ 折叠：点分组头 → setState 增删段键，不写库；
/// ⑤ 拖拽提交：段内 ids 重排 → 回填整侧有序 ids → `AzWriteController.reorderEntries`
///    → LifecycleService.reorder 单事务批量写 sort_order → reload。
///
/// 【所属模块】screens/ledger · 资债 Home
/// 【实现功能】按类型组分类整理资产 / 负债、摘要卡、搜索、快筛、折叠、归档段与拖拽排序；写操作一律交给 AzWriteController。
/// 【使用限制】页面不 import DAO、不直接写库、不持有第二份数据副本；新增流程异步回来必须判 mounted。
/// 【入参与结果】无构造入参；build 返回 AppPageScaffold；动作回调收 groupKey / id / keyword，新增返回 Future<void>。
/// 【异常与调用方处理】createEntry / reorderEntries 的异常由本页 try/catch 后用 SnackBar 提示，保持旧快照；读库失败由 AzController.load 上抛，页面仍展示旧快照。
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  // ── 动态状态：与账户页一样只有这 5 个字段 ─────────────────────
  _AzTab _tab = _AzTab.asset;
  String _filter = 'all';
  String _keyword = '';
  final Set<String> _collapsed = <String>{};
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _side => _tab == _AzTab.asset ? 'asset' : 'liability';

  void _clearSearch() {
    _search.clear();
    setState(() => _keyword = '');
  }

  void _toggleGroup(String key) => setState(() {
        if (!_collapsed.remove(key)) _collapsed.add(key);
      });

  static bool _matches(AzRecord r, String kw) {
    if (kw.isEmpty) return true;
    return '${r.text('name')} ${r.text('note')} ${r.text('asset_class')} '
            '${r.text('liability_type')}'
        .toLowerCase()
        .contains(kw);
  }

  static IconData _groupIcon(String key) => switch (key) {
        'all' => AppIcons.ledger,
        'lend' => AppIcons.finance,
        'invest' => AppIcons.investment,
        'real' => AppIcons.property,
        'business' => AppIcons.category,
        'loan' => AppIcons.accountBank,
        'installment' => AppIcons.accountCreditCard,
        _ => AppIcons.ledger,
      };

  @override
  Widget build(BuildContext context) {
    final AzController az = context.watch<AzController>();
    final AccountController accounts = context.watch<AccountController>();
    final AzData raw = az.data;
    final String side = _side;
    final String kw = _keyword.trim().toLowerCase();
    final bool searching = kw.isNotEmpty;

    // 归档行与账户页一样单独成段：不进类型组、不进任何合计。
    final AzData activeData = AzData(
      assets: raw.assets
          .where((AzRecord r) => !r.boolOf('archived'))
          .toList(growable: false),
      liabilities: raw.liabilities
          .where((AzRecord r) => !r.boolOf('archived'))
          .toList(growable: false),
      rowsByTable: raw.rowsByTable,
      today: raw.today,
    );
    final double assetsTotal = AzMath.assetsTotal(activeData);
    final double liabilitiesTotal = AzMath.liabilitiesTotal(activeData);
    final List<AzGroupStat> allGroups = AzMath.groupStats(activeData, side);
    final List<AzGroupStat> scoped = _filter == 'all'
        ? allGroups
        : allGroups
            .where((AzGroupStat g) => g.groupKey == _filter)
            .toList(growable: false);

    // 搜索只影响列表、不影响统计（与账户页一致）；搜索时合并成一段。
    final List<_AzSection> sections = _sectionsFor(
      activeData,
      scoped,
      side,
      kw,
      searching,
      raw,
    );

    final int totalCount = allGroups.fold<int>(
      0,
      (int p, AzGroupStat g) => p + g.entryCount,
    );
    // 与账户页一致：库里一条记录都没有 → 空态；筛选/搜索后没结果 → 另一套空态。
    final List<AzRecord> sideAll = side == 'asset' ? raw.assets : raw.liabilities;
    final bool nothingAtAll = sideAll.isEmpty;
    final bool nothingShown = sections.isEmpty;

    return AppPageScaffold(
      showAppBar: false,
      padding: const EdgeInsets.fromLTRB(
        0,
        AppSpacingSpec.gapXs,
        0,
        AppLayout.pageBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppPageHeader(
            '资债',
            actions: <Widget>[
              IconButton(
                icon: const Icon(AppIcons.add),
                tooltip: side == 'asset' ? '新增资产' : '新增负债',
                onPressed: () => unawaited(_add()),
              ),
            ],
          ),
          const SizedBox(height: AppSpacingSpec.gapXs),
          // 全宽风景 Hero：与账户页同一张 AppSceneryFrame + AppMetricCard，
          // 不再有 16dp 边距、圆角小卡、居中标题与三指标那套异形排版。
          AppSceneryFrame(
            asset: HeroBackgrounds.of('ledger'),
            child: _heroFor(
              context,
              side: side,
              assetsTotal: assetsTotal,
              liabilitiesTotal: liabilitiesTotal,
              count: totalCount,
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          AppSegmentTabs<_AzTab>(
            options: const <AppSegmentOption<_AzTab>>[
              AppSegmentOption<_AzTab>(value: _AzTab.asset, label: '资产'),
              AppSegmentOption<_AzTab>(value: _AzTab.liability, label: '负债'),
            ],
            selected: _tab,
            onChanged: (_AzTab v) => setState(() {
              _tab = v;
              _filter = 'all';
            }),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          // A1 / A2 只读镜像：与账户页「还款提醒」同一位置、同一张 AppNoteCard。
          // 数值现场取账户侧统计，整卡可点跳账户页，资产侧不重复建可编辑记录。
          GestureDetector(
            onTap: () => context.go('/accounts'),
            child: AppNoteCard(
              title: _kMirrorTitle,
              icon: AppIcons.accounts,
              items: <AppNoteItem>[
                AppNoteItem(
                  '卡里和手上的钱',
                  '${MoneyFormat.yuan0(accounts.stats.spendable)} · 由账户页汇总，这里只读',
                ),
                AppNoteItem(
                  '暂时动不了的钱',
                  '${MoneyFormat.yuan0(accounts.stats.restrictedTotal)} · 由账户页汇总，这里只读',
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          AppSearchInput(
            controller: _search,
            hint: _kSearchHint,
            onChanged: (String v) => setState(() => _keyword = v),
            onClear: _keyword.isEmpty ? null : _clearSearch,
          ),
          const SizedBox(height: AppSpacingSpec.gapXs),
          _filterChips(allGroups),
          const SizedBox(height: AppSpacingSpec.gapSm),
          if (!az.loaded)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacingSpec.gapXl),
              child: Center(child: AppProgress(circular: true)),
            )
          else if (nothingAtAll)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacingSpec.gapXl),
              child: AppEmpty(
                icon: AppIcons.add,
                message: _kEmptyTitle,
                description: _kEmptyDescription,
              ),
            )
          else if (nothingShown)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacingSpec.gapXl),
              child: AppEmpty(
                icon: searching ? AppIcons.search : AppIcons.ledger,
                message: searching ? _kSearchEmptyTitle : _kFilterEmptyTitle,
                description: searching
                    ? _kSearchEmptyDescription
                    : _kFilterEmptyDescription,
              ),
            )
          else ...<Widget>[
            for (final _AzSection s in sections)
              _section(context, s, searching: searching),
          ],
        ],
      ),
    );
  }

  /// 顶部主卡：账户页同一张 [AppMetricCard]，按资产 / 负债 tab 换 label / 数字 / 两格指标。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】用全宽风景卡展示自登记资产合计或待还合计，并给出两格同源指标。
  /// 【使用限制】只读；金额取自 AzMath 对未归档记录的聚合；accent 只取语义色。
  /// 【入参与结果】收 context / side / 两个合计 / 记录数；返回 AppMetricCard。
  /// 【异常与调用方处理】不抛异常；负值按原样展示，由调用方决定是否加「倒欠」文案。
  Widget _heroFor(
    BuildContext context, {
    required String side,
    required double assetsTotal,
    required double liabilitiesTotal,
    required int count,
  }) {
    final AppThemeTokens tokens = context.tokens;
    if (side == 'liability') {
      return AppMetricCard(
        label: '待还合计',
        value: MoneyFormat.yuan0(liabilitiesTotal),
        detail: '共 $count 笔负债，挂卡分期不重复计入。',
        accent: tokens.expense,
        metrics: <AppMetricItem>[
          AppMetricItem('自登记资产', MoneyFormat.yuan0(assetsTotal)),
          AppMetricItem(
            '净资产',
            MoneyFormat.yuan0(assetsTotal - liabilitiesTotal),
          ),
        ],
      );
    }
    return AppMetricCard(
      label: '自登记资产合计',
      value: MoneyFormat.yuan0(assetsTotal),
      detail: '共 $count 条登记记录。',
      metrics: <AppMetricItem>[
        AppMetricItem('待还合计', MoneyFormat.yuan0(liabilitiesTotal)),
        AppMetricItem(
          '净资产',
          MoneyFormat.yuan0(assetsTotal - liabilitiesTotal),
        ),
      ],
    );
  }

  /// 类型组快筛：与账户页共用同一个 [AppFilterChip]，本页零颜色代码。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】渲染「全部 + 当前侧全部类型组」的横滑快筛，数量取各组实时条目数。
  /// 【使用限制】只按类型组过滤，不改统计口径；切换 tab 由 LedgerScreen 重置为 all。
  /// 【入参与结果】收 allGroups；返回 SingleChildScrollView。
  /// 【异常与调用方处理】不抛异常；空组也渲染（数量 0），由下方空态提示。
  Widget _filterChips(List<AzGroupStat> allGroups) {
    final int allCount = allGroups.fold<int>(
      0,
      (int p, AzGroupStat g) => p + g.entryCount,
    );
    final List<({String key, String label, int count})> chips =
        <({String key, String label, int count})>[
      (key: 'all', label: '全部', count: allCount),
      for (final AzGroupStat g in allGroups)
        (key: g.groupKey, label: g.label, count: g.entryCount),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < chips.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: AppSpacingSpec.gapXs),
            AppFilterChip(
              icon: _groupIcon(chips[i].key),
              label: chips[i].label,
              count: chips[i].count,
              selected: _filter == chips[i].key,
              onSelected: () => setState(() => _filter = chips[i].key),
            ),
          ],
        ],
      ),
    );
  }

  /// 段装配：搜索时合并成一段并强制展开；否则按类型组各一段；归档段永远排最后。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】把 AzGroupStat 三级结构展平成 _AzSection，并单独追加「已归档资产」段。
  /// 【使用限制】只读派生；归档行不参与类型组与合计；搜索时归档段同样按关键词过滤。
  /// 【入参与结果】收 activeData / scoped / side / kw / searching / raw；返回 List<_AzSection>。
  /// 【异常与调用方处理】不抛异常；未知类型编码的行由 AzData.typOf 返回 null 后跳过。
  List<_AzSection> _sectionsFor(
    AzData activeData,
    List<AzGroupStat> scoped,
    String side,
    String kw,
    bool searching,
    AzData raw,
  ) {
    final List<_AzSection> out = <_AzSection>[];
    final List<_AzRow> matched = <_AzRow>[];
    for (final AzGroupStat g in scoped) {
      final List<_AzRow> rows = <_AzRow>[];
      double sum = 0;
      for (final AzTypeBlock b in g.typeBlocks) {
        for (final AzRecord r in b.rows) {
          if (!_matches(r, kw)) continue;
          final double? v = b.spec.side == 'asset'
              ? AzMath.assetCurrentValueOf(activeData, r, b.spec)
              : AzMath.valueOf(activeData, r, b.spec);
          rows.add(_AzRow(r, b.spec, v));
          sum += v ?? 0;
        }
      }
      if (searching) {
        matched.addAll(rows);
      } else if (rows.isNotEmpty) {
        out.add(_AzSection(
          key: g.groupKey,
          label: g.label,
          rows: rows,
          total: sum,
        ));
      }
    }
    if (searching && matched.isNotEmpty) {
      out.add(_AzSection(
        key: 'search',
        label: _kSearchGroup,
        rows: matched,
        total: matched.fold<double>(
          0,
          (double p, _AzRow e) => p + (e.amount ?? 0),
        ),
      ));
    }
    if (side == 'asset') {
      final List<_AzRow> archivedRows = <_AzRow>[];
      double archivedSum = 0;
      for (final AzRecord r in raw.assets) {
        if (!r.boolOf('archived') || !_matches(r, kw)) continue;
        final AzTypeSpec? spec = raw.typOf(r);
        if (spec == null) continue;
        final double? v = AzMath.assetCurrentValueOf(raw, r, spec);
        archivedRows.add(_AzRow(r, spec, v));
        archivedSum += v ?? 0;
      }
      if (archivedRows.isNotEmpty) {
        out.add(_AzSection(
          key: 'archived',
          label: _kArchivedSection,
          rows: archivedRows,
          total: archivedSum,
        ));
      }
    }
    return out;
  }

  /// 一段 = AppGroupHeader +（未折叠时）ReorderableListView。
  /// 与账户页 `_group` 同一套：拖柄显式绑定段内下标，搜索结果 / 归档段
  /// 只是不渲染拖柄，列表仍走同一条渲染路径。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】渲染段头、段内合计与可拖拽列表；点击卡片进对应详情页。
  /// 【使用限制】搜索结果与归档段 draggable=false；页面不写库，排序交 AzWriteController。
  /// 【入参与结果】收 context / section / searching；返回 Widget。
  /// 【异常与调用方处理】onReorder 的写库异常由 _reorder try/catch 后提示；不在此吞。
  Widget _section(
    BuildContext context,
    _AzSection s, {
    required bool searching,
  }) {
    final bool forceExpanded = searching || s.key == 'search';
    final bool draggable = !searching && s.key != 'archived';
    final bool collapsed = !forceExpanded && _collapsed.contains(s.key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppGroupHeader(
          label: s.label,
          count: s.rows.length,
          sumText: MoneyFormat.yuan0(s.total),
          collapsed: collapsed,
          onToggle: () => _toggleGroup(s.key),
        ),
        if (!collapsed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: s.rows.length,
              onReorderItem: (int oldIndex, int newIndex) async {
                await _reorder(s, oldIndex, newIndex);
              },
              itemBuilder: (BuildContext context, int i) => AzEntryCard(
                key: ValueKey<int>(s.rows[i].row.id),
                row: s.rows[i].row,
                spec: s.rows[i].spec,
                amount: s.rows[i].amount,
                index: i,
                dragIndex: draggable ? i : null,
                onTap: () => unawaited(_open(s.rows[i].row)),
              ),
            ),
          ),
      ],
    );
  }

  /// 拖拽提交：段内 ids 重排后回填到整侧有序 ids 的原槽位，其它组顺序不动。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】把一次拖动转成整侧 sort_order 的完整有序 id 列表，交给唯一写入口落库。
  /// 【使用限制】必须传整侧全部有效主表 id（含归档），否则 LifecycleService.reorder 会把缺的挤到末尾。
  /// 【入参与结果】收 section / oldIndex / newIndex；返回 Future<void>，调用方必须 await。
  /// 【异常与调用方处理】写库异常用 SnackBar 提示「排序未生效」并保持旧快照，不吞异常后假装成功。
  Future<void> _reorder(
    _AzSection s,
    int oldIndex,
    int newIndex,
  ) async {
    final List<int> groupIds =
        s.rows.map((_AzRow e) => e.row.id).toList();
    int target = newIndex;
    if (target > oldIndex) target -= 1;
    final int moved = groupIds.removeAt(oldIndex);
    groupIds.insert(target, moved);

    final AzData raw = context.read<AzController>().data;
    final List<int> allIds = (_side == 'asset' ? raw.assets : raw.liabilities)
        .map((AzRecord r) => r.id)
        .toList();
    final Set<int> inGroup = s.rows.map((_AzRow e) => e.row.id).toSet();
    final List<int> slots = <int>[
      for (var i = 0; i < allIds.length; i++)
        if (inGroup.contains(allIds[i])) i,
    ];
    final List<int> ordered = List<int>.of(allIds);
    for (var i = 0; i < slots.length && i < groupIds.length; i++) {
      ordered[slots[i]] = groupIds[i];
    }
    try {
      await context.read<AzWriteController>().reorderEntries(_side, ordered);
    } catch (e) {
      if (mounted) {
        AppFeedback.of(context).error('排序未生效：${AppErrorText.of(e)}');
      }
    }
  }

  Future<void> _open(AzRecord row) async {
    if (_side == 'asset') {
      context.push('/ledger/asset/${row.id}');
    } else {
      context.push('/ledger/debt/${row.id}');
    }
  }

  /// 新增两步：先按类型组选类型，再按类型策略填表。
  /// 【所属模块】screens/ledger · 资债 Home
  /// 【实现功能】选类型 → 填表 → 交给 AzWriteController 同事务落库；失败只提示不跳页。
  /// 【使用限制】异步回来必须判 mounted；spec / draft 为 null 直接结束；不得绕过写入口直调 DAO。
  /// 【入参与结果】无入参；返回 Future<void>，内部全部 await。
  /// 【异常与调用方处理】重名 / CHECK / SQL 异常在此 try/catch 后用 SnackBar 提示「保存失败」。
  Future<void> _add() async {
    final String side = _side;
    final AzTypeSpec? spec = await showAzTypeSheet(context, side: side);
    if (spec == null || !mounted) return;
    final AzEntryDraft? draft = await showAzEntrySheet(context, spec);
    if (draft == null || !mounted) return;
    try {
      await context.read<AzWriteController>().createEntry(
            spec,
            draft.mainValues,
            draft.subValues,
            debitFromAccount: draft.debitFromAccount,
          );
    } catch (e) {
      if (!mounted) return;
      AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
    }
  }
}
