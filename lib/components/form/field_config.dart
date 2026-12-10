import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/tokens/app_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/form · 表单契约
/// 【实现功能】`FieldConfig<T>` 统一字段契约 + `FieldContext` 非泛型渲染上下文 + 共享输入框装饰，字段自己描述、自己渲染、自己校验。
/// 【使用限制】`form/` 不 import `fields/`，字段通过 `build(ctx)` 反向注入；`FieldContext` 用 dynamic 收值，具体字段内部自行 `as T?`；`onChanged` 采用规范 4.5.2 的替代签名（value / allValues / patch），全文一致，避免循环 import。
/// 【入参与结果】`FieldConfig({required key, required label, initialValue, hint, helper, required, enabled, readOnly, validators, asyncValidators, visibleWhen, enabledWhen, onChanged, span})`；`build(ctx)` 返回 Widget；`validate(v, all)` 返回 String?，required 由基类统一处理。
/// 【异常与调用方处理】`validate` 不抛异常；`visibleWhen` / `enabledWhen` 必须是无副作用纯函数，若自行抛异常会中断 FormController.patch，调用方需自行保证。
typedef FieldValidator<T> = String? Function(T? value, Map<String, dynamic> allValues);
typedef AsyncFieldValidator<T> = Future<String?> Function(T? value, Map<String, dynamic> allValues);
typedef FieldChanged = void Function(
    dynamic value, Map<String, dynamic> allValues, void Function(String key, dynamic value) patch);

@immutable
class FieldContext {
  const FieldContext({
    required this.value,
    required this.errorText,
    required this.enabled,
    required this.onChanged,
    required this.tokens,
    required this.allValues,
    this.focusNode,
    this.nextFocus,
  });
  final dynamic value;
  final String? errorText;
  final bool enabled;
  final ValueChanged<dynamic> onChanged;
  final AppTokens tokens;
  final Map<String, dynamic> allValues;
  final FocusNode? focusNode;
  final VoidCallback? nextFocus;
}

@immutable
abstract class FieldConfig<T> {
  const FieldConfig({
    required this.key,
    required this.label,
    this.initialValue,
    this.hint,
    this.helper,
    this.required = false,
    this.enabled = true,
    this.readOnly = false,
    this.validators = const [],
    this.asyncValidators = const [],
    this.visibleWhen,
    this.enabledWhen,
    this.onChanged,
    this.span = 1,
  });

  final String key;
  final String label;
  final T? initialValue;
  final String? hint, helper;
  final bool required, enabled, readOnly;
  final List<FieldValidator<T>> validators;
  final List<AsyncFieldValidator<T>> asyncValidators;
  final bool Function(Map<String, dynamic> values)? visibleWhen;
  final bool Function(Map<String, dynamic> values)? enabledWhen;
  final FieldChanged? onChanged;
  final int span;

  Widget build(FieldContext ctx);
  bool get hasOwnLabel => false;

  String? validate(T? v, Map<String, dynamic> all) {
    if (required && (v == null || (v is String && v.trim().isEmpty))) {
      return AppL10n.required(label);
    }
    for (final f in validators) {
      final e = f(v, all);
      if (e != null) return e;
    }
    return null;
  }
}

/// 字段控件共用的输入装饰：不依赖 ThemeData 是否注册 AppTokens 扩展。
InputDecoration fieldDecoration(
  FieldContext ctx, {
  String? hint,
  String? label,
  Widget? prefixIcon,
  Widget? suffixIcon,
  String? suffixText,
  String? helperText,
  String? errorText,
}) {
  final t = ctx.tokens;
  OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(t.radius),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    filled: true,
    fillColor: ctx.enabled ? t.fieldFill : t.disabledFill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapMd, vertical: AppSpacingSpec.gapSm),
    labelText: label,
    hintText: hint,
    helperText: helperText,
    errorText: errorText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    suffixText: suffixText,
    hintStyle: TextStyle(color: t.hint),
    errorStyle: t.errorStyle,
    helperStyle: t.helperStyle,
    border: border(t.fieldBorder, t.borderWidth),
    enabledBorder: border(t.fieldBorder, t.borderWidth),
    focusedBorder: border(t.fieldBorderFocused, AppBorderSpec.emphasis),
    errorBorder: border(t.fieldBorderError, t.borderWidth),
    focusedErrorBorder: border(t.fieldBorderError, AppBorderSpec.emphasis),
    disabledBorder: border(t.disabledText, t.borderWidth),
  );
}
