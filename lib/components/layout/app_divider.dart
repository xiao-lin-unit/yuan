import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/layout · 布局族
/// 【实现功能】统一分隔线；颜色取 colorScheme.outlineVariant，厚度取 AppBorderSpec.hairline，不写 rgba 字面量。
/// 【使用限制】列表项之间的分隔用本组件，不要手写 Container(height:1, color:...)；`indent` 只允许取 AppSpacing 刻度。
/// 【入参与结果】`AppDivider({indent, thickness, color, height})` 返回 Widget；indent 默认 0，color 为空取 colorScheme.outlineVariant，height 为空取 AppSpacingSpec.gapMd。业务有定制中性色时传 color，不另写裸 Divider。
/// 【异常与调用方处理】不抛异常；调用方需自行保证不在已经用 Card 分层的地方再叠分隔线。
class AppDivider extends StatelessWidget {
  const AppDivider({
    super.key,
    this.indent = 0,
    this.thickness = AppBorderSpec.hairline,
    this.color,
    this.height,
  });
  final double indent;
  final double thickness;
  final Color? color;
  final double? height;

  @override
  Widget build(BuildContext context) => Divider(
        color: color ?? AppColorSpec.global(context).outlineVariant,
        thickness: thickness,
        indent: indent,
        endIndent: indent,
        height: height ?? AppSpacingSpec.gapMd,
      );
}
