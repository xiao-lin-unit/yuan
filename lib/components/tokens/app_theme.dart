import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/tokens/app_palette.dart';
import 'package:yuan/components/tokens/app_spacing.dart';
import 'package:yuan/components/tokens/app_theme_variant.dart';
import 'package:yuan/components/tokens/app_tokens.dart';

/// 【所属模块】components/tokens · 设计令牌（主题构建）
/// 【实现功能】`f(seed, brightness)` 一个函数算出 16 套主题；新增第 9 个主题只加一行枚举，零改组件。
/// 【使用限制】禁止在 `build()` 里调用本构建器，ThemeData 必须来自 ThemeProvider 的缓存对象引用；参数不含 `dynamicSchemeVariant` 以兼容 material_ui 导出面，fromSeed 默认 tonalSpot 与规范等效。
/// 【入参与结果】`build(AppThemeVariant, Brightness, {contrastLevel})` 返回 ThemeData（useMaterial3、colorScheme、extensions、inputDecorationTheme、48dp 按钮、卡片、divider、snackBar 主题）；调用方必须把结果放进缓存再交给 MaterialApp。
/// 【异常与调用方处理】不抛异常；`contrastLevel` 仅在 Flutter 3.22+ 有效，SDK 更低时由调用方自行移除该参数（见落地说明）。16 套对比度断言需调用方在 CI 中自行执行。
class AppTheme {
  const AppTheme._();

  static ThemeData build(AppThemeVariant v, Brightness b,
      {double contrastLevel = 0.0}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: v.seed,
      brightness: b,
      contrastLevel: contrastLevel,
    );
    final tokens = AppTokens.fromScheme(scheme, AppPalette.functional(b));
    final radius = BorderRadius.circular(AppRadius.sm);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: <ThemeExtension<dynamic>>[tokens],
      scaffoldBackgroundColor: scheme.surface,
      inputDecorationTheme: tokens.inputDecoration,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSpacing.controlHeight),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSpacing.controlHeight),
          shape: RoundedRectangleBorder(borderRadius: radius),
          side: BorderSide(color: scheme.outline, width: AppBorder.width),
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: AppBorder.width),
      // 组件库备用主题的兜底配色（深底 + 白字，本身是正确配对）。
      // 业务反馈统一走 AppFeedback + AppColorSpec.feedback，显式色对优先。
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
