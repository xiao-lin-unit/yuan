part of '../accounts_screen.dart';
/// 还款提醒 → [AppNoteItem] 列表（纯数据装配，不画 UI）。
/// **软件不估算利息**：只说「要还多少、从哪张卡扣、最低还多少」。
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