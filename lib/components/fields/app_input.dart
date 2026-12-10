import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】单行文本 / 多行文本域 / 密码输入三合一（复用同一控件，不另起组件）；受控值同步、密码显隐是临时 UI 状态不写入 values。
/// 【使用限制】`didUpdateWidget` 仅在外部值与本地不一致时同步 TextEditingController，保留光标位置；`maxLines > 1` 时不固定高度；min/max 由校验器负责不在输入层拦截。
/// 【入参与结果】`AppInput({required config, required ctx})`；`ctx.onChanged` 是唯一写入口；返回 Widget，`textInputAction` 由 ctx.nextFocus 决定 next / done。
/// 【异常与调用方处理】不抛异常；`ctx.onChanged` 内部异常原样上抛，调用方需自行在 FormController.patch 链路里 try/catch。
class AppInput extends StatefulWidget {
  const AppInput({super.key, required this.config, required this.ctx});
  final TextFieldConfig config;
  final FieldContext ctx;

  @override
  State<AppInput> createState() => _AppInputState();
}

class _AppInputState extends State<AppInput> {
  late final TextEditingController _c;
  bool _obscured = true;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.ctx.value as String? ?? '');
    _obscured = widget.config.obscure;
  }

  @override
  void didUpdateWidget(AppInput old) {
    super.didUpdateWidget(old);
    final next = widget.ctx.value as String? ?? '';
    if (_c.text != next) {
      _c.value = _c.value.copyWith(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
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
        obscureText: config.obscure && _obscured,
        maxLength: config.maxLength,
        maxLines: config.obscure ? 1 : config.maxLines,
        keyboardType: config.keyboardType,
        textInputAction: ctx.nextFocus == null
            ? TextInputAction.done
            : TextInputAction.next,
        onEditingComplete: ctx.nextFocus,
        onChanged: ctx.onChanged,
        decoration: fieldDecoration(
          ctx,
          hint: config.hint,
          helperText: ctx.errorText == null ? config.helper : null,
          prefixIcon: config.prefixIcon == null
              ? null
              : Icon(config.prefixIcon),
          suffixText: config.suffixText,
          suffixIcon: config.obscure
              ? IconButton(
                  icon: Icon(_obscured
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscured = !_obscured),
                )
              : null,
        ),
      ),
    );
  }
}
