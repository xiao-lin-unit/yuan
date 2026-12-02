import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart'
    show AppMenuEntry, AppMenuGroup;

/// ④ 关于分区：用组件库 [AppMenuGroup] 重做。
/// 版本行纯展示（无 onTap 即无箭头），「关于本软件」行可点。
class ProfileAboutSection extends StatelessWidget {
  const ProfileAboutSection({
    super.key,
    this.version = '版本 1.0.0',
    this.onAboutTap,
  });

  final String version;
  final VoidCallback? onAboutTap;

  @override
  Widget build(BuildContext context) {
    return AppMenuGroup(<AppMenuEntry>[
      AppMenuEntry(title: version),
      AppMenuEntry(title: '关于本软件', onTap: onAboutTap),
    ]);
  }
}
