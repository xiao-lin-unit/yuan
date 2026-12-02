import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart' as kit;

/// 【所属模块】styles/spec · 留白规格（按组件语义统一配置）
/// 【实现功能】把「每种组件的上下左右留白」收成一张表：页面、卡片、列表行、
///   菜单行、Hero、Sheet、字段、Chip、徽章、搜索框、说明卡、指标卡等各有一项
///   `EdgeInsets`；另给一组 `gap*` 供 SizedBox / Wrap spacing 统一取用。
/// 【使用限制】所有值只由 `kit.AppSpacing` 的 8 点网格刻度组合，**禁止在组件里
///   再写 7/10/13/18/28 这类魔法数**；同一组件的对称内边距不得混用两个刻度。
///   局部布局用的 `EdgeInsets.only(bottom: ...)` 属于「间距」不是「组件留白」，
///   直接用 `gap*`，不要往本表加新项。改一个组件留白只改这里一处。
/// 【入参与结果】全部为 `static const EdgeInsets` / `double`；`zero` 供
///   TextField 的 `contentPadding` 等清零场景。返回常量，不受 BuildContext 影响。
/// 【异常与调用方处理】不抛异常；调用方需自行保证外层 Padding 与内部
///   padding 不重复叠加（规格项只描述"组件自己的内边距"）。
abstract final class AppSpacingSpec {
  const AppSpacingSpec._();

  // ── 页面级 ──────────────────────────────────────────────────────
  static const EdgeInsets pageHorizontal = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.pageHorizontal,
  );

  /// 页面内容区：左右 16，顶部 24（pageTop），底部 40（pageBottom）。
  static const EdgeInsets page = EdgeInsets.fromLTRB(
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s6,
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s10,
  );

  /// 页面首段（从顶部开始、无大底部留白）。
  static const EdgeInsets pageTop = EdgeInsets.fromLTRB(
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s6,
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s2,
  );

  // ── 卡片 / 容器 ────────────────────────────────────────────────
  static const EdgeInsets card = EdgeInsets.all(kit.AppSpacing.s4);
  static const EdgeInsets cardCompact = EdgeInsets.all(kit.AppSpacing.s3);
  static const EdgeInsets cardLoose = EdgeInsets.all(kit.AppSpacing.s6);

  /// 列表行 / 菜单行：左右 16、上下 12。
  static const EdgeInsets listItem = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s4,
    vertical: kit.AppSpacing.s3,
  );

  /// 紧凑列表行：左右 12、上下 8（分类列表 / 资债行沿用）。
  static const EdgeInsets listItemCompact = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s3,
    vertical: kit.AppSpacing.s2,
  );

  static const EdgeInsets menuRow = listItem;
  static const EdgeInsets noteCard = card;
  static const EdgeInsets identityCard = card;

  /// 指标卡：四边 20（比普通卡松一档，给大数字留呼吸）。
  static const EdgeInsets metricCard = EdgeInsets.all(kit.AppSpacing.s5);

  /// 分区标题：左右 16、上 16、下 8。
  static const EdgeInsets groupHeader = EdgeInsets.fromLTRB(
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s4,
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s2,
  );

  /// 页头：左右 16、上 8、下 12。
  static const EdgeInsets pageHeader = EdgeInsets.fromLTRB(
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s2,
    kit.AppSpacing.pageHorizontal,
    kit.AppSpacing.s3,
  );

  // ── 字段 / 选择控件 ────────────────────────────────────────────
  /// 搜索框、单行字段：左右 12。
  static const EdgeInsets fieldHorizontal = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s3,
  );

  /// 多行文本域：左右 12、上下 8。
  static const EdgeInsets field = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s3,
    vertical: kit.AppSpacing.s2,
  );

  /// 快筛 Chip：左右 12（高度由 AppComponentSize.chipHeight 管）。
  static const EdgeInsets filterChip = fieldHorizontal;

  /// 分段 Tabs 内层：四边 4。
  static const EdgeInsets choiceTabsInner = EdgeInsets.all(kit.AppSpacing.s1);

  /// 胶囊标签：左右 16。
  static const EdgeInsets tagHorizontal = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s4,
  );

  /// 徽章 / 状态标记：左右 12、上下 4。
  static const EdgeInsets badge = EdgeInsets.symmetric(
    horizontal: kit.AppSpacing.s3,
    vertical: kit.AppSpacing.s1,
  );

  // ── Sheet 专用 ─────────────────────────────────────────────────
  /// Sheet 指标卡：四边 12。
  static const EdgeInsets sheetMetricCard = cardCompact;

  /// Sheet 选项行 / 标签：左右 16。
  static const EdgeInsets sheetOption = tagHorizontal;

  /// Sheet 变更胶囊：左右 12。
  static const EdgeInsets sheetPill = fieldHorizontal;

  /// Sheet 外壳横向留白：左右 16。
  static const EdgeInsets sheetHorizontal = pageHorizontal;

  // ── 间距（SizedBox / Wrap spacing） ─────────────────────────────
  static const double gapXxs = kit.AppSpacing.s1;
  static const double gapXs = kit.AppSpacing.s2;
  static const double gapSm = kit.AppSpacing.s3;
  static const double gapMd = kit.AppSpacing.s4;
  static const double gapLg = kit.AppSpacing.s6;
  static const double gapXl = kit.AppSpacing.s8;

  static const EdgeInsets zero = EdgeInsets.zero;
}
