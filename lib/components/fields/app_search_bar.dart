import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】移动端搜索栏；受控值 + 键盘 search action 直接提交，历史记录持久化由业务层做，组件不写文件。
/// 【使用限制】`showHistory` 只影响展示提示，历史数据源由调用方提供；`onSubmitted` 为空时收键盘但不改值。
/// 【入参与结果】`AppSearchBar({required config, required ctx})`；`ctx.onChanged` 收 String；返回 Widget。
/// 【异常与调用方处理】不抛异常；`onSubmitted` 内部异常原样上抛，调用方需自行 try/catch 处理搜索失败。
class AppSearchBar extends StatefulWidget {
  const AppSearchBar({super.key, required this.config, required this.ctx});
  final SearchFieldConfig config;
  final FieldContext ctx;

  @override
  State<AppSearchBar> createState() => _AppSearchBarState();
}

class _AppSearchBarState extends State<AppSearchBar> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.ctx.value as String? ?? '');
  }

  @override
  void didUpdateWidget(AppSearchBar old) {
    super.didUpdateWidget(old);
    final next = widget.ctx.value as String? ?? '';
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
  Widget build(BuildContext context) => Semantics(
        textField: true,
        label: widget.config.label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: TextField(
            controller: _c,
            focusNode: widget.ctx.focusNode,
            enabled: widget.ctx.enabled,
            textInputAction: TextInputAction.search,
            onChanged: widget.ctx.onChanged,
            onSubmitted: (v) {
              widget.config.onSubmitted?.call(v);
              widget.ctx.nextFocus?.call();
            },
            decoration: fieldDecoration(
              widget.ctx,
              hint: widget.config.placeholder ?? widget.config.hint,
              prefixIcon: const Icon(Icons.search),
            ),
          ),
        ),
      );
}
