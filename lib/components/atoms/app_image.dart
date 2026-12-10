import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】统一图片占位 / 错误态 / 圆角；不写死色值与尺寸，全部取 colorScheme 与 AppRadius。
/// 【使用限制】`builder` 逃生口可换成缓存/网络实现，组件不直接依赖 image_picker；`semanticLabel` 为空时按装饰图处理。
/// 【入参与结果】`AppImage({imageProvider, width, height, fit, semanticLabel, builder})`；imageProvider 为 null 时渲染占位。
/// 【异常与调用方处理】图片加载失败由 Flutter 的 Image 自行上报，本组件只提供 errorBuilder 占位；调用方需自行决定是否记录日志。
class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    this.imageProvider,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.semanticLabel,
    this.builder,
  });
  final ImageProvider? imageProvider;
  final double? width;
  final double? height;
  final BoxFit fit;
  final String? semanticLabel;
  final Widget Function(BuildContext)? builder;

  @override
  Widget build(BuildContext context) {
    if (builder != null) return builder!(context);
    final scheme = AppColorSpec.global(context);
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined,
          size: AppIconSize.lg, color: scheme.onSurfaceVariant),
    );
    if (imageProvider == null) return placeholder;
    return Semantics(
      label: semanticLabel,
      image: semanticLabel != null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
        child: Image(
          image: imageProvider!,
          width: width,
          height: height,
          fit: fit,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => placeholder,
        ),
      ),
    );
  }
}
