import 'package:material_ui/material_ui.dart';

import 'app_stroke.dart';
import 'theme_tokens.dart';

/// 全软件共用的**容器装饰**工厂。
///
/// 判定标准：只有被 ≥2 个不同组件使用的装饰才允许放在这里。
/// 只属于某个组件的形状留在组件文件顶部的 `_k*` 私有常量区。
///
/// 【A 标准】统一到「克制中性卡片风」：中性底 + 10dp 圆角 + 8 点网格留白，
/// 颜色只从 ColorScheme 角色色取，8 套主题 × 日夜自动跟随，零脏色。
///
/// 【本轮：卡片 / 列表项去掉边框】
/// `card()` / `item()` **默认不再画描边**：卡片之间靠 `surfaceContainerLow`
/// 与页面 `surface` 的明度差 + 留白 + 字阶分层，不再靠一圈线把内容框起来。
/// 以前每个 Hero、每个菜单组、每个账户行、每个资债行都带一圈
/// `outlineVariant`，一屏叠十几个框，就是「边框看起来太宽」的根因。
/// 两个方法都保留 [border] 逃生口（默认 false），个别确实需要轮廓的场景
/// 显式传 true 即可，不用再回退整份文件。
///
/// 【其余边框统一收细】`sheet()` / `field()` / `outline()` 仍保留线，
/// 常规线宽统一收细到 0.5dp；聚焦 / 选中 / 错误这类需要辨识的线走 1dp。
/// 两个数值都只在 [AppStroke] 定义一次，全项目只有一个线宽真源。
///
/// 这是**全软件换肤的唯一总源**：改这里，22 个业务页面 + 45 个
/// commons 展示件 + 全部 Sheet 内容的表面一起变，业务侧一行不用动。
abstract final class AppDecorations {
  /// 页面级卡片：中性底 + 圆角，**默认无描边**、无阴影。
  ///
  /// [border] 仅供少数确实需要轮廓的场景显式开启；默认 false。
  static BoxDecoration card(BuildContext context, {bool border = false}) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: border
          ? Border.all(color: cs.outlineVariant, width: AppBorder.thin)
          : null,
    );
  }

  /// 列表项 / 分区内容：与卡片同一套中性底，**默认无描边**。
  /// 层级靠留白与字阶，不靠描边、也不靠阴影堆叠。
  static BoxDecoration item(BuildContext context, {bool border = false}) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: border
          ? Border.all(color: cs.outlineVariant, width: AppBorder.thin)
          : null,
    );
  }

  /// 弹层 / BottomSheet 容器：不透明 surface + 发丝线 + 极轻阴影。
  /// 弹层浮在内容之上，仍需要一道边界提示「这是浮层」，但线宽收细。
  static BoxDecoration sheet(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surface,
      borderRadius:
          const BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      border: Border.all(color: cs.outlineVariant, width: AppBorder.thin),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: cs.shadow.withValues(alpha: 0.08),
          blurRadius: 24,
          offset: const Offset(0, -4),
        ),
      ],
    );
  }

  /// 表单输入框容器：中性底 + 发丝线。
  ///
  /// 输入框是少数**必须**保留轮廓的场景 —— 它靠边框告诉用户「这里能填」；
  /// 卡片 / 列表项不需要这层提示，所以只有这里有线。
  static BoxDecoration field(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: Border.all(color: cs.outlineVariant, width: AppBorder.thin),
    );
  }

  /// 图标徽章容器：A 标准下**忽略**传入的彩色 container / gradient / glow，
  /// 统一中性底 + 单色图标，去掉「每页一个色相锚点」。
  /// 参数保留（调用方零改动），旧版彩色逻辑想回退时只需恢复本方法。
  static BoxDecoration iconBadge(
    BuildContext context,
    Color container, {
    Gradient? gradient,
    bool glow = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AppRadius.small),
    );
  }

  /// 纯描边（禁用态、空槽位）：本质就是一条线，保留但按新线宽收细。
  static BoxDecoration outline(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: AppStroke.all(context),
    );
  }
}
