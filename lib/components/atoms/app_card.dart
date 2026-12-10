import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_elevation.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】统一卡片；圆角、内边距、阴影全部取令牌与 colorScheme，禁止组件里写 13/18/28 之类非网格值。
/// 【使用限制】`padding` 只能是 AppSpacing 三档（cardPaddingCompact / cardPadding / cardPaddingLoose）；`onTap` 为 null 时不加点击语义与波纹；`builder` 逃生口可完全接管内容。
/// 【入参与结果】`AppCard({child, onTap, level, padding, builder})` 返回 Widget；level 传给 AppElevation.of 决定阴影层数。
/// 【异常与调用方处理】不抛异常；`onTap` 内部异常原样上抛，调用方需自行 try/catch。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.level = 1,
    this.padding = AppSpacingSpec.cardPaddingValue,
    this.builder,
  });
  final Widget child;
  final VoidCallback? onTap;
  final int level;
  final double padding;
  final Widget Function(BuildContext)? builder;

  @override
  Widget build(BuildContext context) {
    final scheme = AppColorSpec.global(context);
    final content = Padding(
      padding: EdgeInsets.all(padding),
      child: builder?.call(context) ?? child,
    );
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceCard),
          boxShadow: AppElevation.of(scheme, level: level),
        ),
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceCard),
                child: content,
              ),
      ),
    );
  }
}
