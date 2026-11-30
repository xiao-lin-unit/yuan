import 'package:material_ui/material_ui.dart';
import '../tokens/app_metrics.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】统一字阶，文字一律取 `textTheme`，组件内不写 fontSize 字面量，系统字号缩放由 AppRoot 夹取。
/// 【使用限制】禁止固定高度包裹长文本；`maxLines` 与 overflow 由调用方按容器决定；不判断 isDark，颜色只从 colorScheme 角色取。
/// 【入参与结果】`AppTypography(text, {variant, color, maxLines, textAlign})` 返回 Widget；variant 默认 body。
/// 【异常与调用方处理】不抛异常；未命中的 variant 由 switch 穷尽保证编译期覆盖，调用方无需兜底。
enum AppTextVariant { display, headline, title, body, bodySm, label, caption }

class AppTypography extends StatelessWidget {
  const AppTypography(
    this.text, {
    super.key,
    this.variant = AppTextVariant.body,
    this.color,
    this.maxLines,
    this.textAlign,
    this.semanticLabel,
  });
  final String text;
  final AppTextVariant variant;
  final Color? color;
  final int? maxLines;
  final TextAlign? textAlign;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final base = switch (variant) {
      AppTextVariant.display => theme.displaySmall,
      AppTextVariant.headline => theme.headlineSmall,
      AppTextVariant.title => theme.titleMedium,
      AppTextVariant.body => theme.bodyLarge,
      AppTextVariant.bodySm => theme.bodyMedium,
      AppTextVariant.label => theme.labelLarge,
      AppTextVariant.caption => theme.bodySmall,
    };
    return Text(
      text,
      style: base?.copyWith(color: color),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: textAlign,
      semanticsLabel: semanticLabel,
    );
  }
}
