import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/service/image/image_storage.dart';
import 'package:yuan/styles/theme_tokens.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const int _kCacheScale = 2;

/// 图片展示形态
enum ImageShape { rect, circle }

/// 全项目唯一的图片展示组件。
///
/// 传 [ref] 或直接传数据库里的 [stored] 字符串都行；
/// 内部统一 resolve → Image.file → 缓存解码 → 失败降级占位。
/// 头像、凭证、分类图标……不再各写一遍 FutureBuilder + Image.file。
class AppImageRef extends StatelessWidget {
  final ImageRef? ref;

  /// 数据库里的原始值，方便直接传，不必先解析
  final String? stored;

  final double size;
  final ImageShape shape;
  final double radius;
  final BoxFit fit;
  final Widget? placeholder;

  const AppImageRef({
    super.key,
    this.ref,
    this.stored,
    required this.size,
    this.shape = ImageShape.rect,
    this.radius = 8,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  ImageRef? get _ref => ref ?? ImageRef.tryDecode(stored);

  Widget _fallback(BuildContext context) =>
      placeholder ??
      Container(
        width: size,
        height: size,
        color: context.tokens.field,
      );

  @override
  Widget build(BuildContext context) {
    final imageRef = _ref;

    if (imageRef == null) {
      return SizedBox(width: size, height: size, child: _fallback(context));
    }

    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder<File?>(
        future: ImageStorage.instance.resolve(imageRef),
        builder: (context, snapshot) {
          Widget child;
          final file = snapshot.data;

          if (file == null) {
            child = _fallback(context);
          } else {
            child = Image.file(
              file,
              width: size,
              height: size,
              fit: fit,
              // 38px 头像只解码 76px，避免整张大图进内存
              cacheWidth: (size * _kCacheScale).toInt(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _fallback(context),
            );
          }

          return shape == ImageShape.circle
              ? ClipOval(child: child)
              : ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: child,
                );
        },
      ),
    );
  }
}
