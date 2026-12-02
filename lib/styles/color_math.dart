import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 主题颜色的「计算」层。
///
/// 以前换主题色只是把 8 个硬编码常量塞进 `ColorScheme.fromSeed`，
/// 没有对比度校验、没有语义色和谐化、没有亮暗色调适配。
/// 这里把颜色运算集中成纯函数，供 AppTheme / AppThemeTokens 调用。
class ColorMath {
  ColorMath._();

  /// sRGB 相对亮度（WCAG 2.1 定义）。用 toARGB32() 取通道，
  /// 避免新旧 Flutter 里 Color.r / Color.red 类型不一致。
  static double relativeLuminance(Color color) {
    final argb = color.toARGB32();
    double linearize(int v) {
      final c = v / 255.0;
      return c <= 0.04045
          ? c / 12.92
          : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = linearize((argb >> 16) & 0xFF);
    final g = linearize((argb >> 8) & 0xFF);
    final b = linearize(argb & 0xFF);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  /// 对比度比值，范围 1..21
  static double contrastRatio(Color a, Color b) {
    final la = relativeLuminance(a);
    final lb = relativeLuminance(b);
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// 给定背景，选黑或白作为前景，保证至少 4.5:1（WCAG AA 正文）。
  static Color onColorFor(Color background) {
    return contrastRatio(Colors.white, background) >=
            contrastRatio(Colors.black, background)
        ? Colors.white
        : Colors.black;
  }

  /// 前景不达标时，朝 [onColorFor] 插值到刚好达标，避免直接用纯黑/纯白太生硬。
  static Color ensureContrast(
    Color foreground,
    Color background, {
    double minimum = 4.5,
  }) {
    if (contrastRatio(foreground, background) >= minimum) return foreground;
    final target = onColorFor(background);
    for (var t = 0.05; t <= 1.0; t += 0.05) {
      final candidate = Color.lerp(foreground, target, t) ?? target;
      if (contrastRatio(candidate, background) >= minimum) return candidate;
    }
    return target;
  }

  /// M3 风格的颜色和谐化：把 design 色相朝 seed 色相旋转，最多 [maxDegrees]。
  /// HCT 需要额外依赖，这里用 HSL 做工程近似，效果一致且零依赖。
  ///
  /// ⚠️ **语义色不要再用它**。`AppThemeTokens.fromScheme` 曾拿它把收入绿 /
  /// 支出红 / 信息蓝拉向主题种子，导致粉色主题下找不到一个真正的对比色
  /// （「全部向主题色偏向」）。现在语义色只做明暗 tone 适配；本函数保留
  /// 给确需与主题协调的装饰色使用。
  static Color harmonize(Color design, Color seed, {double maxDegrees = 15}) {
    final d = HSLColor.fromColor(design);
    final s = HSLColor.fromColor(seed);
    // 无彩色（灰/黑/白）没有色相，不参与和谐化
    if (d.saturation < 0.05 || s.saturation < 0.05) return design;

    final diff = ((s.hue - d.hue + 540) % 360) - 180; // -180..180
    if (diff.abs() <= maxDegrees) return design;
    final shifted = (d.hue + (diff > 0 ? maxDegrees : -maxDegrees)) % 360;
    return d.withHue(shifted).toColor();
  }

  /// 语义色按明暗取不同明度：亮色用深 tone 配白字，暗色用浅 tone 配黑字。
  static Color toneFor(Color base, Brightness brightness) {
    final hsl = HSLColor.fromColor(base);
    final target = brightness == Brightness.dark ? 0.72 : 0.38;
    return hsl.withLightness(target).toColor();
  }

  /// 给 `ColorScheme.fromSeed` 的派生色板留一层**极轻**的饱和上限，
  /// 只防极端霓虹种子色刺眼，不再把主题色压成灰白。
  ///
  /// 【本轮口径变更：主题色要明显】旧版把 container 类 cap 到 0.30~0.34，
  /// 相当于把饱和度砍掉三分之二：实测 `#D7E3FF`(S=1.00) → `#E4E8F2`(S=0.34)，
  /// 加上 `surfaceTint` 也被 cap、卡片又改成中性 surface，"换主题色几乎看不
  /// 出来、像掺了灰白"的根因就在这里。现在 cap 提到 0.70~0.88，
  /// M3 派生色（S 通常 0.4~0.6）**完整透传**，只有极少数高饱和种子会被削一点。
  ///
  /// 仍然只改饱和度、不动明度：`onPrimary / onPrimaryContainer` 等前景
  /// 的对比度不受影响；亮暗两套走同一函数，换任意种子色都成立。
  /// 想彻底不压，把 cap 全部改成 1.0 即可，无需改调用点。
  static ColorScheme soften(ColorScheme scheme) {
    Color capSat(Color c, double cap) {
      final hsl = HSLColor.fromColor(c);
      if (hsl.saturation < 0.04) return c;
      return hsl.withSaturation(math.min(hsl.saturation, cap)).toColor();
    }

    return scheme.copyWith(
      primary: capSat(scheme.primary, 0.88),
      primaryContainer: capSat(scheme.primaryContainer, 0.72),
      secondary: capSat(scheme.secondary, 0.78),
      secondaryContainer: capSat(scheme.secondaryContainer, 0.70),
      tertiary: capSat(scheme.tertiary, 0.82),
      tertiaryContainer: capSat(scheme.tertiaryContainer, 0.70),
      surfaceTint: capSat(scheme.surfaceTint, 0.72),
    );
  }

  /// 高对比度档位（0 标准 / 1 中 / 2 高）。
  /// 不重算整个色板，只把文字与描边往 onSurface 拉近。
  static ColorScheme boostContrast(ColorScheme scheme, double level) {
    if (level <= 0) return scheme;
    final t = (level / 2.0).clamp(0.0, 1.0).toDouble();

    Color pull(Color from, Color to, double amount) =>
        Color.lerp(from, to, t * amount) ?? from;

    final extreme = scheme.brightness == Brightness.dark
        ? Colors.white
        : Colors.black;

    return scheme.copyWith(
      onSurface: pull(scheme.onSurface, extreme, 0.75),
      onSurfaceVariant: pull(scheme.onSurfaceVariant, scheme.onSurface, 0.6),
      outline: pull(scheme.outline, scheme.onSurface, 0.6),
      outlineVariant: pull(scheme.outlineVariant, scheme.onSurface, 0.4),
    );
  }
}
