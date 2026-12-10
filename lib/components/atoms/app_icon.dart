import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】统一图标尺寸与语义色，所有图标走 AppIconSize，禁止散落的 18/22/26 字面量。
/// 【使用限制】`color` 不传时取 colorScheme.onSurfaceVariant；装饰性图标必须传 semanticLabel 为 null 并由 Semantics 标为 excludeSemantics，功能性图标必须传 label。
/// 【入参与结果】`AppIcon(IconData, {size, color, semanticLabel})` 返回 Widget；size 默认 AppIconSize.md。
/// 【异常与调用方处理】不抛异常；调用方需自行判断图标是装饰还是功能，并决定是否传 semanticLabel。
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size = AppIconSize.md,
    this.color,
    this.semanticLabel,
  });
  final IconData icon;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Icon(
        icon,
        size: size,
        color: color ?? AppColorSpec.global(context).onSurfaceVariant,
        semanticLabel: semanticLabel,
      );
}
