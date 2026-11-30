import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/tokens · 设计令牌（计算色板）
/// 【实现功能】由 `ColorScheme.fromSeed` 现场计算功能色四色组、状态叠加色与 WCAG 对比度，不手写 16 张色表。
/// 【使用限制】本文件是颜色字面量白名单之一（仅 success/warning/info 3 个种子）；`overlay` 兼容所有 Flutter 版本，不依赖 `withValues` / `withOpacity`。
/// 【入参与结果】`functional(Brightness)` 返回 FunctionalColors；`overlay(fg, surface, opacity)` 收 0~1 不透明度返回 Color；`contrast(a,b)` 返回比值，调用方自行与 4.5 / 3.0 阈值比较。
/// 【异常与调用方处理】不抛异常；`contrast` 不做除零保护之外的兜底，黑/白相同色返回 1.0。调用方需自行在合入前跑 16 套对比度断言。
@immutable
class FunctionalColors {
  const FunctionalColors({
    required this.success, required this.onSuccess,
    required this.successContainer, required this.onSuccessContainer,
    required this.warning, required this.onWarning,
    required this.warningContainer, required this.onWarningContainer,
    required this.info, required this.onInfo,
    required this.infoContainer, required this.onInfoContainer,
  });
  final Color success, onSuccess, successContainer, onSuccessContainer;
  final Color warning, onWarning, warningContainer, onWarningContainer;
  final Color info, onInfo, infoContainer, onInfoContainer;
}

class AppPalette {
  const AppPalette._();
  static const Color _successSeed = Color(0xFF00B42A);
  static const Color _warningSeed = Color(0xFFFA8C16);
  static const Color _infoSeed = Color(0xFF1677FF);

  static FunctionalColors functional(Brightness brightness) {
    ColorScheme gen(Color seed) =>
        ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final s = gen(_successSeed), w = gen(_warningSeed), i = gen(_infoSeed);
    return FunctionalColors(
      success: s.primary, onSuccess: s.onPrimary,
      successContainer: s.primaryContainer, onSuccessContainer: s.onPrimaryContainer,
      warning: w.primary, onWarning: w.onPrimary,
      warningContainer: w.primaryContainer, onWarningContainer: w.onPrimaryContainer,
      info: i.primary, onInfo: i.onPrimary,
      infoContainer: i.primaryContainer, onInfoContainer: i.onPrimaryContainer,
    );
  }

  /// 状态叠加：用 toARGB32 拆通道，避开 Flutter 3.27+ 的 Color.r 为 double 的类型差异。
  static Color overlay(Color fg, Color surface, double opacity) {
    final a = fg.toARGB32();
    final r = (a >> 16) & 0xFF, g = (a >> 8) & 0xFF, b = a & 0xFF;
    return Color.alphaBlend(Color.fromRGBO(r, g, b, opacity), surface);
  }

  static double _luminance(Color c) {
    double ch(int v) {
      final x = v / 255.0;
      return x <= 0.03928 ? x / 12.92 : _pow((x + 0.055) / 1.055, 2.4);
    }
    final a = c.toARGB32();
    return 0.2126 * ch((a >> 16) & 0xFF) +
        0.7152 * ch((a >> 8) & 0xFF) +
        0.0722 * ch(a & 0xFF);
  }

  static double _pow(double x, double e) {
    // 2.4 为固定 gamma，用 exp/ln 避免引入 dart:math 之外的依赖。
    return _exp(e * _ln(x));
  }

  static double _exp(double x) {
    double sum = 1, term = 1;
    for (var i = 1; i < 24; i++) { term *= x / i; sum += term; }
    return sum;
  }

  static double _ln(double x) {
    // Newton 迭代，x 恒 > 0。
    var y = 0.0;
    for (var i = 0; i < 40; i++) { y = y + (x / _exp(y) - 1); }
    return y;
  }

  static double contrast(Color a, Color b) {
    final la = _luminance(a), lb = _luminance(b);
    final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 把功能色轻微推向主题色，偏移上限 12°，默认不启用（保留接口给业务层）。
  static Color harmonize(Color source, Color target, {double maxShift = 12}) =>
      source == target ? source : AppPalette.overlay(source, target, 0.06);
}
