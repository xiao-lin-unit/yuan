import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart' show AppIdentityCard;
import 'package:yuan/screens/profile/widgets/user/user_avatar.dart';

import 'package:yuan/database/user/user_info.dart';
import 'package:yuan/service/user/user_controller.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/screens/profile/widgets/user/edit_profile_sheet.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// ① 用户分区：用组件库 [AppIdentityCard] 重做，去掉手写卡面装饰。
/// 业务逻辑（打开编辑 Sheet → UserController.updateProfile）一行未改。
class ProfileUserSection extends StatelessWidget {
  const ProfileUserSection({super.key});

  Future<void> _openEdit(BuildContext context, UserInfo user) async {
    await showEditProfileSheet(
      context,
      initialName: user.username,
      initialSub: user.userSub,
      initialRef: user.avatarRef,
      onSave: (values) async {
        await context.read<UserController>().updateProfile(
              username: values.text('name').trim(),
              userSub: values.text('sub').trim(),
              avatar: values.raw('avatar'),
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final UserInfo? user = context.watch<UserController>().user;
    if (user == null) {
      return const SizedBox(height: AppLayout.listItemMinHeight + AppSpacingSpec.gapLg);
    }
    return AppIdentityCard(
      name: user.username,
      subtitle: user.userSub,
      avatar: UserAvatar(avatarRef: user.avatarRef),
      actionLabel: '编辑资料',
      onAction: () => unawaited(_openEdit(context, user)),
    );
  }
}
