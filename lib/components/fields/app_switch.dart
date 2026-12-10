import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】开关；SwitchListTile 自带标题与副标题（hasOwnLabel=true），不套 FormItem。
/// 【使用限制】颜色取 colorScheme.primary，不写死；外层必须保证 48dp 可点区；显隐等临时状态不写入 values。
/// 【入参与结果】`AppSwitch({required config, required ctx})`；`ctx.onChanged` 收 bool；返回 Widget。
/// 【异常与调用方处理】不抛异常；`ctx.onChanged` 内部异常原样上抛，调用方需自行 try/catch。
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.config, required this.ctx});
  final SwitchFieldConfig config;
  final FieldContext ctx;

  @override
  Widget build(BuildContext context) {
    final value = (ctx.value as bool?) ?? false;
    return Semantics(
      toggled: value,
      enabled: ctx.enabled,
      label: config.label,
      child: SizedBox(
        height: AppSpacingSpec.touchTarget,
        child: SwitchListTile(
          value: value,
          onChanged: ctx.enabled ? ctx.onChanged : null,
          title: Text(config.label),
          subtitle: config.subtitle == null ? null : Text(config.subtitle!),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}
