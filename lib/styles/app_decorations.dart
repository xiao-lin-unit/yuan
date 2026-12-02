import 'package:material_ui/material_ui.dart';

import 'app_stroke.dart';
import 'theme_tokens.dart';

/// 全软件共用的**容器装饰**工厂。
///
/// 判定标准：只有被 ≥2 个不同组件使用的装饰才允许放在这里。
/// 只属于某个组件的形状留在组件文件顶部的 `_k*` 私有常量区。
///
/// 【本轮 A 标准】统一到「克制中性卡片风」：
///   · 底色 = `surfaceContainerLow`，描边 = `outlineVariant` 极细发丝线；
///   · 去掉渐变实色块、彩色光晕、重阴影、装饰线；
///   · 圆角统一 10dp（AppRadius.small），8 点网格留白由调用方负责；
///   · 颜色只从 ColorScheme 角色色取，8 套主题 × 日夜自动跟随，零脏色。
///
/// 这是**全软件换肤的唯一总源**：改这里，22 个业务页面 + 45 个
/// commons 展示件 + 全部 Sheet 内容的表面一起变，业务侧一行不用动。
abstract final class AppDecorations {
  /// 页面级卡片：中性底 + 极细发丝线，无阴影。
  static BoxDecoration card(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: Border.all(color: cs.outlineVariant, width: AppBorder.thin),
    );
  }

  /// 列表项 / 分区内容：与卡片同一套中性底 + 发丝线。
  /// A 标准下层级靠留白与字阶，不靠阴影堆叠。
  static BoxDecoration item(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: Border.all(color: cs.outlineVariant, width: AppBorder.thin),
    );
  }

  /// 弹层 / BottomSheet 容器：不透明 surface + 发丝线 + 极轻阴影。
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
  /// 与列表卡是同一套表面语言；输入框的「这里能填」靠边框 + 聚焦态
  /// 区分，不再靠灰度差。label 已移到框上方（sheet_inputs.dart）。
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
  ///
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

  /// 纯描边（禁用态、空槽位）
  static BoxDecoration outline(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: AppStroke.all(context),
    );
  }
}
