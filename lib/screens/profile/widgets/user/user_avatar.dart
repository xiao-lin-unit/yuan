import 'package:material_ui/material_ui.dart';
import 'package:yuan/service/image/image_ref.dart';

import '../../../commons/icons/app_icons.dart';
import '../../../commons/image/app_image.dart';

/// 头像：图片能力仍走 commons 的 AppImage（吃 ImageRef + ImageStorage），
/// 组件库 atoms/AppImage 吃 ImageProvider，两者不同源，不强行替换。
/// 占位底由项目 tokens.field 改成中性 surfaceContainerHighest，
/// 去掉「每页一个色相锚点」的旧视觉。
const double _kAvatarSize = 40;
const double _kPlaceholderIconRatio = 0.6;

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.avatarRef});
  final ImageRef? avatarRef;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return AppImage(
      ref: avatarRef,
      size: _kAvatarSize,
      shape: ImageShape.circle,
      placeholder: ClipOval(
        child: Container(
          color: cs.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Icon(
            AppIcons.user,
            size: _kAvatarSize * _kPlaceholderIconRatio,
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
