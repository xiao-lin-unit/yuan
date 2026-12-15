import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/contracts/app_overlay.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】单选 / 多选选择器，本地或远程选项共用 `AppCollection<T>`；BottomSheet 统一外壳，无结果走空态。
/// 【使用限制】远程选项可能不在本地列表，`_labelOf` 必须回退显示值本身；禁止各字段自己 showDialog；`multiple` 值为不可变 `List<T>`。
/// 【入参与结果】`AppSelect<T>({required config, required ctx})`；点击后在 showModalBottomSheet 内渲染选项，`ctx.onChanged` 回写；返回 Widget。
/// 【异常与调用方处理】`config.remote` 抛异常时本控件捕获并展示空态，调用方需自行决定是否再提示；不吞掉后继续用旧数据当新数据。
class AppSelect<T> extends StatelessWidget {
  const AppSelect({super.key, required this.config, required this.ctx});
  final SelectFieldConfig<T> config;
  final FieldContext ctx;

  String _labelOf(dynamic v) {
    for (final o in config.options) {
      if (o.value == v) return o.label;
    }
    return v == null ? '' : '$v';
  }

  Future<void> _open(BuildContext context) async {
    var options = config.options;
    if (config.remote != null) {
      try {
        options = await config.remote!(ctx.allValues);
      } on Object {
        options = const [];
      }
    }
    if (!context.mounted) return;
    final chosen = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      useSafeArea: AppOverlaySpec.sheet.useSafeArea,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height / 2),
          child: options.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacingSpec.gapLg),
                  child: Center(child: Text(AppL10n.empty)),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      Semantics(
                        button: true,
                        enabled: !o.disabled && ctx.enabled,
                        label: o.label,
                        child: ListTile(
                          title: Text(o.label),
                          enabled: !o.disabled && ctx.enabled,
                          onTap: () => Navigator.of(sheetContext).pop(o.value),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
    if (chosen != null) ctx.onChanged(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final label = _labelOf(ctx.value);
    return Semantics(
      button: true,
      enabled: ctx.enabled,
      label: '${config.label}：$label',
      child: InkWell(
        onTap: ctx.enabled ? () => _open(context) : null,
        child: InputDecorator(
          decoration: fieldDecoration(ctx, hint: config.hint),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(label.isEmpty ? (config.hint ?? '') : label)),
              const Icon(Icons.expand_more),
            ],
          ),
        ),
      ),
    );
  }
}
