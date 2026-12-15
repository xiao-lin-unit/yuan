import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_date_time.dart';
import 'package:yuan/components/contracts/app_option.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/app_date_picker.dart';
import 'package:yuan/components/fields/app_input.dart';
import 'package:yuan/components/fields/app_number.dart';
import 'package:yuan/components/fields/app_search_bar.dart';
import 'package:yuan/components/fields/app_select.dart';
import 'package:yuan/components/fields/app_switch.dart';

/// 【所属模块】components/fields · 字段配置
/// 【实现功能】6 类 P0 字段配置（文本 / 数字 / 单选 / 开关 / 日期 / 搜索），每个配置自己 `build(ctx)` 渲染对应控件，容器零改动即可新增字段类型。
/// 【使用限制】配置类只描述差异参数，公共项继承自 FieldConfig；`SelectFieldConfig` 的 options 必须是不可变 `List<AppOption<T>>`；日期区间值用 AppDateRange。
/// 【入参与结果】各配置构造收 `key / label` + 差异参数；`build(ctx)` 返回 Widget；`hasOwnLabel` 仅 SwitchFieldConfig 为 true（不套 FormItem）。
/// 【异常与调用方处理】`build` 不抛异常；远程选项、异步校验等可能抛异常的逻辑由调用方在 remote / asyncValidators 内自行 try/catch。
@immutable
class TextFieldConfig extends FieldConfig<String> {
  const TextFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.hint,
    super.helper,
    super.required,
    super.enabled,
    super.readOnly,
    super.validators,
    super.asyncValidators,
    super.visibleWhen,
    super.enabledWhen,
    super.onChanged,
    super.span,
    this.maxLength,
    this.maxLines = 1,
    this.obscure = false,
    this.keyboardType,
    this.prefixIcon,
    this.suffixText,
  });
  final int? maxLength;
  final int maxLines;
  final bool obscure;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;
  final String? suffixText;

  @override
  Widget build(FieldContext ctx) => AppInput(config: this, ctx: ctx);
}

@immutable
class NumberFieldConfig extends FieldConfig<num> {
  const NumberFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.hint,
    super.helper,
    super.required,
    super.enabled,
    super.readOnly,
    super.validators,
    super.asyncValidators,
    super.visibleWhen,
    super.enabledWhen,
    super.onChanged,
    super.span,
    this.min,
    this.max,
    this.decimal = 0,
    this.unit,
  });
  final num? min, max;
  final int decimal;
  final String? unit;

  bool get signed => (min ?? 0) < 0;

  @override
  Widget build(FieldContext ctx) => AppNumber(config: this, ctx: ctx);
}

@immutable
class SelectFieldConfig<T> extends FieldConfig<T> {
  const SelectFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.hint,
    super.helper,
    super.required,
    super.enabled,
    super.readOnly,
    super.validators,
    super.asyncValidators,
    super.visibleWhen,
    super.enabledWhen,
    super.onChanged,
    super.span,
    this.options = const [],
    this.remote,
    this.multiple = false,
    this.searchable = false,
  });
  final List<AppOption<T>> options;
  final Future<List<AppOption<T>>> Function(Map<String, dynamic>)? remote;
  final bool multiple;
  final bool searchable;

  @override
  Widget build(FieldContext ctx) => AppSelect<T>(config: this, ctx: ctx);
}

@immutable
class SwitchFieldConfig extends FieldConfig<bool> {
  const SwitchFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.helper,
    super.required,
    super.enabled,
    super.readOnly,
    super.visibleWhen,
    super.enabledWhen,
    super.onChanged,
    super.span,
    this.subtitle,
  });
  final String? subtitle;

  @override
  bool get hasOwnLabel => true;

  @override
  Widget build(FieldContext ctx) => AppSwitch(config: this, ctx: ctx);
}

@immutable
class DateFieldConfig extends FieldConfig<DateTime> {
  const DateFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.hint,
    super.helper,
    super.required,
    super.enabled,
    super.readOnly,
    super.validators,
    super.visibleWhen,
    super.enabledWhen,
    super.onChanged,
    super.span,
    this.mode = AppDateMode.date,
    this.firstDate,
    this.lastDate,
    this.format = 'yyyy-MM-dd',
    this.use24Hour = true,
  });
  final AppDateMode mode;
  final DateTime? firstDate, lastDate;
  final String format;
  final bool use24Hour;

  @override
  Widget build(FieldContext ctx) => AppDatePicker(config: this, ctx: ctx);
}

@immutable
class SearchFieldConfig extends FieldConfig<String> {
  const SearchFieldConfig({
    required super.key,
    required super.label,
    super.initialValue,
    super.hint,
    super.enabled,
    super.visibleWhen,
    super.onChanged,
    super.span,
    this.placeholder,
    this.showHistory = true,
    this.onSubmitted,
  });
  final String? placeholder;
  final bool showHistory;
  final ValueChanged<String>? onSubmitted;

  @override
  bool get hasOwnLabel => true;

  @override
  Widget build(FieldContext ctx) => AppSearchBar(config: this, ctx: ctx);
}
