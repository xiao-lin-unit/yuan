part of '../ledger_screen.dart';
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
/// 【入参与结果】无构造入参；build 返回 AppPageScaffold；动作回调收 groupKey / id / keyword，新增返回 `Future<void>`。
/// 【异常与调用方处理】createEntry / reorderEntries 的异常由本页 try/catch 后用 SnackBar 提示，保持旧快照；读库失败由 AzController.load 上抛，页面仍展示旧快照。