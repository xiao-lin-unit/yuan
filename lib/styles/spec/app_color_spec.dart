import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/data/app_scenery.dart';
import 'package:yuan/styles/app_fixed_colors.dart';
import 'package:yuan/styles/app_stroke.dart';
import 'package:yuan/styles/theme_tokens.dart'
    show AppThemeTokens, AppColorEmphasis;

/// 【所属模块】styles/spec · 颜色规格（唯一分类目录）
/// 【实现功能】把全软件颜色入口收成一个文件，按**六组分类**登记：
///   ① 全局色 = 当前 ColorScheme 角色色（唯一真源，不复制、不另造色板）；
///   ② 语义色 = 收入/支出/提醒/信息（与主题种子解耦）；
///   ③ 固定色 = 图标固定彩色（与主题、明暗完全解耦）；
///   ④ 特殊位置色 = Hero / 底导 / 弹层 / 品牌头 / 选中标记；
///   ⑤ 组件色 = 按组件语义分组的容器、文字、徽章、描边色；
///   ⑥ 反馈浮层色 = SnackBar 四档提示的「背景 / 前景 / 语义强调色」严格配对。
/// 【统一配置标准】① 全局色：组件不得直接写 `Theme.of(context).colorScheme`，
///   一律 `AppColorSpec.global(context)`；②~⑥ 语义/固定/特殊/组件/反馈按分类接口取。
///   **⑥ 是硬约束**：反馈背景与文字必须成对取，禁止只改 backgroundColor 而让
///   文字继承 `snackBarTheme.contentTextStyle`（那是 `onInverseSurface` 白字，
///   配浅色容器底会看不清）。
/// 【使用限制】本文件**不定义任何新的颜色数值**：所有值取自 ColorScheme、
///   AppThemeTokens、AppFixedColors、AppStroke、AppColorEmphasis。
///   想改主题色请改 seed / fromSeed / soften，想改选中浓淡请改 accentTint，
///   不要在本文件里写 `Color(0x...)`。组件只从这里取色，不直接拼 lerp。
/// 【入参与结果】`global(context)` 返回 ColorScheme；`semanticOf(cs, tokens)` /
///   `specialOf(cs)` / `componentOf(cs)` / `feedbackOf(cs)` 返回不可变分组对象（永不为空）；
///   `fixedIcon(icon, {key, index})` 返回 FixedIconPalette。
///   带 context 的 `semantic/special/component` 是上述三者的便捷包装。
/// 【异常与调用方处理】不抛异常；`extension<AppThemeTokens>()` 未注册时
///   由 `AppThemeTokens.fromScheme` 现场派生兜底，功能正确但少一层定制。
///   调用方无需 try/catch；在 MaterialApp 之下使用即可拿到有效 Theme。

/// ② 记账语义色：与主题种子解耦，方向必须一眼可辨。
@immutable
class AppSemanticColors {
  const AppSemanticColors({
    required this.income,
    required this.onIncome,
    required this.expense,
    required this.onExpense,
    required this.warning,
    required this.onWarning,
    required this.info,
    required this.onInfo,
  });

  final Color income, onIncome;
  final Color expense, onExpense;
  final Color warning, onWarning;
  final Color info, onInfo;
}

/// ④ 特殊位置色：整屏只有这几处允许「大面积 / 高辨识」用色。
@immutable
class AppSpecialColors {
  const AppSpecialColors({
    required this.heroSurface,
    required this.heroOnSurface,
    required this.selectedTint,
    required this.selectedIcon,
    required this.selectedLabel,
    required this.chipSelected,
    required this.onChipSelected,
    required this.sheetSurface,
    required this.sheetBorder,
    required this.brandHeader,
    required this.onBrandHeader,
    required this.sceneryScrim,
  });

  /// Hero 卡：信息层保持中性，主题色不铺满（B/D 旋钮未开启）。
  final Color heroSurface, heroOnSurface;

  /// 选中 / 导航标记：淡底 + 图标 + 文字三层，全部跟随当前主题色。
  final Color selectedTint, selectedIcon, selectedLabel;

  /// 快筛 Chip：实心主色 + onPrimary，对比度由 ColorScheme 保证。
  final Color chipSelected, onChipSelected;

  /// BottomSheet 浮层：不透明 surface + 角色色描边。
  final Color sheetSurface, sheetBorder;

  /// 详情页品牌头：只有一条顶栏染色。
  final Color brandHeader, onBrandHeader;

  /// 风景 Hero 之上恒定的可读性遮罩（不随主题变）。
  final Color sceneryScrim;
}

/// ⑤ 组件色：按组件语义分组，取色与现有总源严格一致。
@immutable
class AppComponentColors {
  const AppComponentColors({
    required this.card,
    required this.onCard,
    required this.tile,
    required this.field,
    required this.badge,
    required this.iconBadge,
    required this.chipIdle,
    required this.onChipIdle,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.divider,
    required this.outline,
    required this.requiredMark,
  });

  final Color card, onCard;
  final Color tile, field, badge, iconBadge;
  final Color chipIdle, onChipIdle;
  final Color primaryContainer, onPrimaryContainer;
  final Color divider, outline;

  /// 表单必填星号：取 M3 error 角色（红色，不随主题种子变化），
  /// 与 label 的 onSurface / onSurfaceVariant 形成明确区分。
  final Color requiredMark;
}

/// 【所属模块】styles/spec · ⑥ 反馈浮层色 · 单档色对
/// 【实现功能】把一条 SnackBar 提示所需的三色打包：底 [background]、字
///   [foreground]、语义强调 [accent]（左侧图标）。**背景与前景必须由同一组
///   ColorScheme 角色配对**（`xxxContainer` ↔ `onXxxContainer`），保证对比度。
/// 【使用限制】不可变；只由 `AppColorSpec.feedbackOf` 构造，组件不得自行
///   拼 `Color.lerp` 或把 [foreground] 换成 `onInverseSurface`。
/// 【入参与结果】三个必填 Color，全部非 null；调用方直接消费，不需判空。
/// 【异常与调用方处理】不抛异常；构造为常量，调用方无需 try/catch。
@immutable
class AppFeedbackTone {
  const AppFeedbackTone({
    required this.background,
    required this.foreground,
    required this.accent,
  });

  final Color background;
  final Color foreground;
  final Color accent;
}

/// 【所属模块】styles/spec · ⑥ 反馈浮层色 · 四档目录
/// 【实现功能】登记 info / success / warning / error 四档提示色对。默认
///   `themed` 档：四档统一取当前主题 `primaryContainer` 底 +
///   `onPrimaryContainer` 深字（**背景跟主题走**），语义只由 [AppFeedbackTone.accent]
///   与图标表达；`semanticTone: true` 备用档：各用自身语义容器底 +
///   `onXxxContainer`，错误仍是红系。两档都严格配对，对比度由 ColorScheme 保证。
/// 【使用限制】只由 `AppColorSpec.feedback(context)` 取得；组件按 level 选档，
///   不要自己 switch `ColorScheme`。**`accent` 只用于图标/竖条，不作整块底色**。
/// 【入参与结果】四个必填 `AppFeedbackTone`，全部非 null；不可变。
/// 【异常与调用方处理】不抛异常；调用方无需 try/catch。
@immutable
class AppFeedbackColors {
  const AppFeedbackColors({
    required this.info,
    required this.success,
    required this.warning,
    required this.error,
  });

  final AppFeedbackTone info;
  final AppFeedbackTone success;
  final AppFeedbackTone warning;
  final AppFeedbackTone error;
}

abstract final class AppColorSpec {
  const AppColorSpec._();

  // ── ① 全局色 ────────────────────────────────────────────────────
  /// 唯一全局真源。`ColorScheme.fromSeed → boostContrast → soften` 的
  /// 生成链在 `AppTheme.schemeFor`，这里只取不造。
  static ColorScheme global(BuildContext context) =>
      Theme.of(context).colorScheme;

  // ── ② 语义色 ────────────────────────────────────────────────────
  static AppThemeTokens _tokensOf(ColorScheme cs, AppThemeTokens? tokens) =>
      tokens ?? AppThemeTokens.fromScheme(cs, cs.primary);

  static AppSemanticColors semanticOf(
    ColorScheme cs,
    AppThemeTokens? tokens,
  ) {
    final t = _tokensOf(cs, tokens);
    return AppSemanticColors(
      income: t.income,
      onIncome: t.onIncome,
      expense: t.expense,
      onExpense: t.onExpense,
      warning: t.warning,
      onWarning: t.onWarning,
      info: t.info,
      onInfo: t.onInfo,
    );
  }

  static AppSemanticColors semantic(BuildContext context) {
    final cs = global(context);
    return semanticOf(cs, Theme.of(context).extension<AppThemeTokens>());
  }

  // ── ③ 固定色 ────────────────────────────────────────────────────
  /// 色表本体在 `app_fixed_colors.dart`（10 组写死色对）。这里只登记入口，
  /// 保持「一个文件能查到所有颜色分类」。
  static FixedIconPalette fixedIcon(
    IconData icon, {
    String? key,
    int index = 0,
  }) =>
      AppFixedColors.forIcon(icon, key: key, index: index);

  static FixedIconPalette fixedByKey(String? key) =>
      AppFixedColors.byKey(key);

  // ── ④ 特殊位置色 ────────────────────────────────────────────────
  static AppSpecialColors specialOf(ColorScheme cs) {
    // 与 settings.dart 旧写法完全同构：lerp(surface, primary, accentTint)。
    final selectedTint = Color.lerp(
          cs.surface,
          cs.primary,
          AppColorEmphasis.accentTint,
        ) ??
        cs.surfaceContainerHigh;
    return AppSpecialColors(
      heroSurface: cs.surfaceContainerLow,
      heroOnSurface: cs.onSurface,
      selectedTint: selectedTint,
      selectedIcon: cs.primary,
      selectedLabel: cs.onSurface,
      chipSelected: cs.primary,
      onChipSelected: cs.onPrimary,
      sheetSurface: cs.surface,
      sheetBorder: cs.outlineVariant,
      brandHeader: cs.primary,
      onBrandHeader: cs.onPrimary,
      // 直接引用 AppScenery 的既有常量，不在这里另写 hex。
      sceneryScrim: AppScenery.scrimBottom,
    );
  }

  static AppSpecialColors special(BuildContext context) =>
      specialOf(global(context));

  // ── ⑤ 组件色 ────────────────────────────────────────────────────
  static AppComponentColors componentOf(
    ColorScheme cs, [
    AppThemeTokens? tokens,
  ]) {
    // AppFilterChip 的未选底取 tokens.card（surfaceTint=0 时即中性容器色），
    // 扩展没注册时按明暗兜底，与组件原逻辑逐字一致。
    final chipIdle = tokens?.card ??
        (cs.brightness == Brightness.dark
            ? cs.surfaceContainerHigh
            : cs.surfaceContainerLow);
    return AppComponentColors(
      card: cs.surfaceContainerLow,
      onCard: cs.onSurface,
      tile: cs.surfaceContainerLow,
      field: cs.surfaceContainerLow,
      badge: cs.surfaceContainerHighest,
      iconBadge: cs.surfaceContainerHighest,
      chipIdle: chipIdle,
      onChipIdle: cs.onSurfaceVariant,
      primaryContainer: cs.primaryContainer,
      onPrimaryContainer: cs.onPrimaryContainer,
      divider: AppStroke.colorFor(cs),
      outline: cs.outlineVariant,
      requiredMark: cs.error,
    );
  }

  static AppComponentColors component(BuildContext context) {
    final cs = global(context);
    return componentOf(cs, Theme.of(context).extension<AppThemeTokens>());
  }

  // ── ⑥ 反馈浮层色 ──────────────────────────────────────────────
  /// 【所属模块】styles/spec · ⑥ 反馈浮层色（计算入口）
  /// 【实现功能】按 [semanticTone] 生成四档 SnackBar 色对。默认 `false` =
  ///   **主题色底**（`primaryContainer` / `onPrimaryContainer`），四档共用主题色、
  ///   靠 accent 图标区分语义；`true` = 语义容器底（error 红系 / warning 橙系 /
  ///   success 绿系 / info 深底）。两档的 foreground 都与 background 严格配对。
  /// 【使用限制】只从 `ColorScheme` / `AppThemeTokens` 取值，不写 hex、不拼 lerp；
  ///   **不得只取 background 而漏掉 foreground** —— 那是本次「粉红底白字」的根因。
  ///   想切回「错误红底」只需把组件里的 `feedback(context)` 加 `semanticTone: true`。
  /// 【入参与结果】[cs] 必填；[tokens] 选填（未注册时现场派生）；[semanticTone]
  ///   选填默认 false。返回不可变 `AppFeedbackColors`，永不为空。
  /// 【异常与调用方处理】不抛异常；`AppThemeTokens.fromScheme` 对任意有效
  ///   ColorScheme 都能派生，调用方无需 try/catch。在 MaterialApp 之下取 cs 即可。
  static AppFeedbackColors feedbackOf(
    ColorScheme cs, {
    AppThemeTokens? tokens,
    bool semanticTone = false,
  }) {
    final s = semanticOf(cs, tokens);
    if (!semanticTone) {
      // 主题色优先：青碧主题下四条提示都是青碧底，不再冒出一块粉红。
      // foreground 用同一组的 onPrimaryContainer，日/夜对比度都由 M3 保证。
      final Color bg = cs.primaryContainer;
      final Color fg = cs.onPrimaryContainer;
      return AppFeedbackColors(
        info: AppFeedbackTone(background: bg, foreground: fg, accent: cs.primary),
        success: AppFeedbackTone(
            background: bg, foreground: fg, accent: s.income),
        warning: AppFeedbackTone(
            background: bg, foreground: fg, accent: s.warning),
        error: AppFeedbackTone(background: bg, foreground: fg, accent: cs.error),
      );
    }
    // 备用档：语义容器底 + 同组 onXxxContainer（严格配对，不再配白字）。
    return AppFeedbackColors(
      info: AppFeedbackTone(
        background: cs.inverseSurface,
        foreground: cs.onInverseSurface,
        accent: cs.primary,
      ),
      success: AppFeedbackTone(
        background: cs.secondaryContainer,
        foreground: cs.onSecondaryContainer,
        accent: s.income,
      ),
      warning: AppFeedbackTone(
        background: cs.tertiaryContainer,
        foreground: cs.onTertiaryContainer,
        accent: s.warning,
      ),
      error: AppFeedbackTone(
        background: cs.errorContainer,
        foreground: cs.onErrorContainer,
        accent: cs.error,
      ),
    );
  }

  /// 【所属模块】styles/spec · ⑥ 反馈浮层色（context 便捷入口）
  /// 【实现功能】取当前 Theme 的 ColorScheme 与 AppThemeTokens，调 [feedbackOf]。
  /// 【使用限制】必须在 MaterialApp 之下、有有效 Theme 的 context 调用；组件
  ///   只走本入口，不直接 `Theme.of(context).colorScheme`（统一配置标准 2.6）。
  /// 【入参与结果】[context] 必填；[semanticTone] 选填默认 false；返回不可变
  ///   `AppFeedbackColors`，调用方按 level 选一档后**同时**用它的 background 与
  ///   foreground，不得只取其一。
  /// 【异常与调用方处理】不抛异常；未注册 `AppThemeTokens` 扩展时现场派生兜底，
  ///   调用方无需 try/catch。
  static AppFeedbackColors feedback(
    BuildContext context, {
    bool semanticTone = false,
  }) {
    final cs = global(context);
    return feedbackOf(
      cs,
      tokens: Theme.of(context).extension<AppThemeTokens>(),
      semanticTone: semanticTone,
    );
  }
}
