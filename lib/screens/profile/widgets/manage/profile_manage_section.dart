import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart'
    show AppMenuEntry, AppMenuGroup;

import 'package:yuan/components/icons/app_icons.dart';

/// ③ 管理分区：用组件库 [AppMenuGroup] 重做。
/// 点击行为仍由上层 ProfileScreen 统一拼路由，本分区只回传 key。
class ProfileManageSection extends StatelessWidget {
  const ProfileManageSection({super.key, this.onItemTap});

  /// 上层回调，参数是数据项的 key（String?），不是菜单数据对象。
  final void Function(String? key)? onItemTap;

  static const List<AppMenuEntry> _items = <AppMenuEntry>[
    AppMenuEntry(
      icon: AppIcons.category,
      title: '分类管理',
      subtitle: '自定义收支分类',
    ),
    AppMenuEntry(
      icon: AppIcons.trash,
      title: '回收站',
      subtitle: '误删可恢复',
    ),
  ];

  static const List<String?> _keys = <String?>['category', 'trash'];

  @override
  Widget build(BuildContext context) {
    final List<AppMenuEntry> entries = <AppMenuEntry>[
      for (int i = 0; i < _items.length; i++)
        AppMenuEntry(
          icon: _items[i].icon,
          title: _items[i].title,
          subtitle: _items[i].subtitle,
          onTap: onItemTap == null ? null : () => onItemTap!(_keys[i]),
        ),
    ];
    return AppMenuGroup(entries);
  }
}
