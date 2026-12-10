import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/tokens/app_palette.dart';
import 'package:yuan/components/tokens/app_spacing.dart';

/// 【所属模块】components/tokens · 设计令牌（ThemeExtension）
/// 【实现功能】把控件高度、圆角、边框、语义色、输入框装饰、三种文本样式收进一个 ThemeExtension；`of(context)` 未注册扩展时从当前 ColorScheme 现场派生，因此不改 main.dart 也能吃到项目现有的 8 种子 × 日夜主题。
/// 【使用限制】唯一构建入口 `AppTokens.fromScheme(scheme, functional)`；组件代码只读 `AppTokens.of(context)` 与 `Theme.of(context).colorScheme`，禁止 `brightness == Brightness.dark` 分支；`copyWith` / `lerp` 必须完整，否则日夜切换动画跳变。
/// 【入参与结果】`fromScheme(ColorScheme, FunctionalColors)` 返回不可变 AppTokens；`of(BuildContext)` 返回 AppTokens（永不为空）；字段含 controlHeight / radius / borderWidth / success|warning|info 四色组 / fieldFill / fieldBorder* / hint / disabled* / focusRing / hoverOverlay / pressedOverlay / labelStyle / helperStyle / errorStyle / inputDecoration。
/// 【异常与调用方处理】不抛异常；`lerp` 遇到非 AppTokens 的 other 时返回 this。调用方若希望主题切换有补间动画，需自行在 MaterialApp 的 ThemeData.extensions 注册本扩展；未注册时功能正确但无插值动画。
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.controlHeight,
    required this.radius,
    required this.borderWidth,
    required this.success, required this.onSuccess,
    required this.warning, required this.onWarning,
    required this.info, required this.onInfo,
    required this.fieldFill,
    required this.fieldBorder, required this.fieldBorderFocused,
    required this.fieldBorderError,
    required this.hint, required this.disabledText, required this.disabledFill,
    required this.focusRing, required this.hoverOverlay, required this.pressedOverlay,
    required this.labelStyle, required this.helperStyle, required this.errorStyle,
    required this.inputDecoration,
  });

  final double controlHeight, radius, borderWidth;
  final Color success, onSuccess, warning, onWarning, info, onInfo;
  final Color fieldFill, fieldBorder, fieldBorderFocused, fieldBorderError;
  final Color hint, disabledText, disabledFill, focusRing, hoverOverlay, pressedOverlay;
  final TextStyle labelStyle, helperStyle, errorStyle;
  final InputDecorationTheme inputDecoration;

  static final Map<int, AppTokens> _derived = <int, AppTokens>{};

  factory AppTokens.fromScheme(ColorScheme s, FunctionalColors f) {
    final fill = s.brightness == Brightness.dark
        ? s.surfaceContainerHigh
        : s.surfaceContainerHighest;
    OutlineInputBorder outline(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: c, width: w),
        );
    final base = ThemeData(useMaterial3: true).textTheme;
    return AppTokens(
      controlHeight: AppSpacing.controlHeight,
      radius: AppRadius.sm,
      borderWidth: AppBorder.width,
      success: f.success, onSuccess: f.onSuccess,
      warning: f.warning, onWarning: f.onWarning,
      info: f.info, onInfo: f.onInfo,
      fieldFill: fill,
      fieldBorder: s.outlineVariant,
      fieldBorderFocused: s.primary,
      fieldBorderError: s.error,
      hint: s.onSurfaceVariant,
      disabledText: AppPalette.overlay(s.onSurface, s.surface, .38),
      disabledFill: AppPalette.overlay(s.onSurface, s.surface, .04),
      focusRing: AppPalette.overlay(s.primary, s.surface, .12),
      hoverOverlay: AppPalette.overlay(s.onSurface, s.surface, .08),
      pressedOverlay: AppPalette.overlay(s.onSurface, s.surface, .12),
      labelStyle: (base.bodyMedium ?? const TextStyle()).copyWith(color: s.onSurface),
      helperStyle: (base.bodySmall ?? const TextStyle()).copyWith(color: s.onSurfaceVariant),
      errorStyle: (base.bodySmall ?? const TextStyle()).copyWith(color: s.error),
      inputDecoration: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s4, vertical: AppSpacing.s3),
        border: outline(s.outlineVariant, AppBorder.width),
        enabledBorder: outline(s.outlineVariant, AppBorder.width),
        focusedBorder: outline(s.primary, AppBorder.widthFocused),
        errorBorder: outline(s.error, AppBorder.width),
        focusedErrorBorder: outline(s.error, AppBorder.widthFocused),
        disabledBorder: outline(AppPalette.overlay(s.onSurface, fill, .12), AppBorder.width),
        hintStyle: (base.bodyMedium ?? const TextStyle()).copyWith(color: s.onSurfaceVariant),
        errorStyle: (base.bodySmall ?? const TextStyle()).copyWith(color: s.error),
        helperStyle: (base.bodySmall ?? const TextStyle()).copyWith(color: s.onSurfaceVariant),
      ),
    );
  }

  static AppTokens of(BuildContext context) {
    final theme = Theme.of(context);
    final registered = theme.extension<AppTokens>();
    if (registered != null) return registered;
    final key = theme.colorScheme.primary.toARGB32() ^ theme.brightness.index;
    return _derived.putIfAbsent(key,
        () => AppTokens.fromScheme(theme.colorScheme, AppPalette.functional(theme.brightness)));
  }

  @override
  AppTokens copyWith({
    double? controlHeight, double? radius, double? borderWidth,
    Color? success, Color? onSuccess, Color? warning, Color? onWarning,
    Color? info, Color? onInfo,
    Color? fieldFill, Color? fieldBorder, Color? fieldBorderFocused, Color? fieldBorderError,
    Color? hint, Color? disabledText, Color? disabledFill,
    Color? focusRing, Color? hoverOverlay, Color? pressedOverlay,
    TextStyle? labelStyle, TextStyle? helperStyle, TextStyle? errorStyle,
    InputDecorationTheme? inputDecoration,
  }) => AppTokens(
    controlHeight: controlHeight ?? this.controlHeight,
    radius: radius ?? this.radius,
    borderWidth: borderWidth ?? this.borderWidth,
    success: success ?? this.success, onSuccess: onSuccess ?? this.onSuccess,
    warning: warning ?? this.warning, onWarning: onWarning ?? this.onWarning,
    info: info ?? this.info, onInfo: onInfo ?? this.onInfo,
    fieldFill: fieldFill ?? this.fieldFill,
    fieldBorder: fieldBorder ?? this.fieldBorder,
    fieldBorderFocused: fieldBorderFocused ?? this.fieldBorderFocused,
    fieldBorderError: fieldBorderError ?? this.fieldBorderError,
    hint: hint ?? this.hint,
    disabledText: disabledText ?? this.disabledText,
    disabledFill: disabledFill ?? this.disabledFill,
    focusRing: focusRing ?? this.focusRing,
    hoverOverlay: hoverOverlay ?? this.hoverOverlay,
    pressedOverlay: pressedOverlay ?? this.pressedOverlay,
    labelStyle: labelStyle ?? this.labelStyle,
    helperStyle: helperStyle ?? this.helperStyle,
    errorStyle: errorStyle ?? this.errorStyle,
    inputDecoration: inputDecoration ?? this.inputDecoration,
  );

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    double d(double a, double b) => a + (b - a) * t;
    TextStyle s(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t) ?? a;
    return AppTokens(
      controlHeight: d(controlHeight, other.controlHeight),
      radius: d(radius, other.radius),
      borderWidth: d(borderWidth, other.borderWidth),
      success: c(success, other.success), onSuccess: c(onSuccess, other.onSuccess),
      warning: c(warning, other.warning), onWarning: c(onWarning, other.onWarning),
      info: c(info, other.info), onInfo: c(onInfo, other.onInfo),
      fieldFill: c(fieldFill, other.fieldFill),
      fieldBorder: c(fieldBorder, other.fieldBorder),
      fieldBorderFocused: c(fieldBorderFocused, other.fieldBorderFocused),
      fieldBorderError: c(fieldBorderError, other.fieldBorderError),
      hint: c(hint, other.hint),
      disabledText: c(disabledText, other.disabledText),
      disabledFill: c(disabledFill, other.disabledFill),
      focusRing: c(focusRing, other.focusRing),
      hoverOverlay: c(hoverOverlay, other.hoverOverlay),
      pressedOverlay: c(pressedOverlay, other.pressedOverlay),
      labelStyle: s(labelStyle, other.labelStyle),
      helperStyle: s(helperStyle, other.helperStyle),
      errorStyle: s(errorStyle, other.errorStyle),
      inputDecoration: _lerpInputDecoration(
          inputDecoration, other.inputDecoration, t),
    );
  }
}

/// Flutter 3.x 全系的 [InputDecorationTheme] 都**没有**静态 `lerp`；
/// 逐字段插值要引用它的全部构造参数（filled / isDense / contentPadding /
/// labelStyle / 五种 Border / hintStyle / errorStyle / helperStyle /
/// constraints / prefixIconConstraints / ...），跨 SDK 版本极易漏字段或
/// 遇到新增字段。这里做「填充色补间 + 其余在 t=0.5 临界阶跃」：
///   · 编译不依赖任何版本敏感 API；
///   · 主题切换时输入框底色跟着渐变，不会从浅色突然跳到深色；
///   · 其余字段本来就是同一 seed 下计算出来的角色色，阶跃不产生脏色。
/// 若宿主已把 AppTokens 注册进 ThemeData.extensions，ThemeExtension.lerp
/// 会持续回调本函数，主题切换动画依然生效。
InputDecorationTheme _lerpInputDecoration(
    InputDecorationTheme a, InputDecorationTheme b, double t) {
  final base = t < 0.5 ? a : b;
  final fill = Color.lerp(a.fillColor, b.fillColor, t);
  if (fill == null) return base;
  return base.copyWith(fillColor: fill);
}
