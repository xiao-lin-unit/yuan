import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】数字输入；整数/小数位由 formatter 过滤，min/max 交给校验器；单位后缀与可选符号由配置推导。
/// 【使用限制】解析失败传 null 交由 required/校验器报错，禁止用 maxLength 限制输入字符数；`decimal` 只允许非负整数。
/// 【入参与结果】`AppNumber({required config, required ctx})`；`ctx.onChanged` 收 num?；返回 Widget。
/// 【异常与调用方处理】不抛异常；num.tryParse 失败时回调传 null，调用方需自行在校验器里处理必填。
class AppNumber extends StatefulWidget {
  const AppNumber({super.key, required this.config, required this.ctx});
  final NumberFieldConfig config;
  final FieldContext ctx;

  @override
  State<AppNumber> createState() => _AppNumberState();
}

class _AppNumberState extends State<AppNumber> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: _text(widget.ctx.value));
  }

  String _text(dynamic v) => v == null ? '' : '$v';

  @override
  void didUpdateWidget(AppNumber old) {
    super.didUpdateWidget(old);
    final next = _text(widget.ctx.value);
    if (_c.text != next) {
      _c.value = _c.value.copyWith(
          text: next, selection: TextSelection.collapsed(offset: next.length));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final ctx = widget.ctx;
    return Semantics(
      textField: true,
      enabled: ctx.enabled,
      label: config.label,
      child: TextField(
        controller: _c,
        focusNode: ctx.focusNode,
        enabled: ctx.enabled,
        readOnly: config.readOnly,
        keyboardType: TextInputType.numberWithOptions(
            decimal: config.decimal > 0, signed: config.signed),
        inputFormatters: [_DecimalLimitFormatter(config.decimal, config.signed)],
        textInputAction:
            ctx.nextFocus == null ? TextInputAction.done : TextInputAction.next,
        onEditingComplete: ctx.nextFocus,
        onChanged: (raw) => ctx.onChanged(num.tryParse(raw)),
        decoration: fieldDecoration(
          ctx,
          hint: config.hint,
          suffixText: config.unit,
          helperText: ctx.errorText == null ? config.helper : null,
        ),
      ),
    );
  }
}

class _DecimalLimitFormatter extends TextInputFormatter {
  _DecimalLimitFormatter(this.decimal, this.signed);
  final int decimal;
  final bool signed;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final prefix = signed ? r'^-?' : r'^';
    final tail = decimal <= 0
        ? r'\d*'
        : r'\d*\.?\d{0,' + decimal.toString() + r'}';
    final re = RegExp(prefix + tail);
    final m = re.firstMatch(newValue.text);
    if (m == null || m.group(0) == newValue.text) return newValue;
    return newValue.copyWith(
      text: m.group(0)!,
      selection: TextSelection.collapsed(offset: m.group(0)!.length),
    );
  }
}
