import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yuan/components/components.dart'
    show AppMenuEntry, AppMenuGroup;

import 'package:yuan/settings.dart';
import 'package:yuan/theme.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/select_sheet_content.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_models.dart';

/// ② 功能分区：用组件库 [AppMenuGroup] 重做。
/// 主题选择弹层仍走 [SelectSheetContent] + 先写盘再通知的异步链路；
/// 本轮只把 8 个色块从「原始种子色」换成「实际生效的 cs.primary」，
/// 消除「预览鲜红、界面灰粉」的落差（见 AppTheme.effectivePrimary）。
const String _kThemeSheetTitle = '主题颜色';
const String _kThemeSheetSubtitle = '选择后应用到整个软件';
const String _kThemeApplyLabel = '应用';

class ProfileFunctionSection extends StatelessWidget {
  const ProfileFunctionSection({super.key});

  /// 打开主题选择弹层。以前是 `cycleSeed()` 盲切，现在是单选列表 +
  /// 确认应用；主题切换是「先 await 写 SharedPreferences，再改内存通知」
  /// 的异步链路，必须走 SelectSheetContent 的等待成功后再关闭。
  Future<void> _openThemeSheet(BuildContext context) async {
    final controller = context.read<ThemeController>();
    // 色块不再是原始种子色，而是该种子在当前明暗 / 对比度下**实际生效**
    // 的 cs.primary；与 AppTheme._build 共用同一份色板生成链路。
    final brightness =
        controller.isDark(context) ? Brightness.dark : Brightness.light;
    final contrast = controller.contrast;

    await AppSheetShell.show<String>(
      context,
      header: const SheetHeader(
        title: _kThemeSheetTitle,
        subtitle: _kThemeSheetSubtitle,
      ),
      child: SelectSheetContent<String>(
        actionLabel: _kThemeApplyLabel,
        action: false,
        initialValue: controller.seedKey,
        options: <SheetOption<String>>[
          for (final key in ColorSetting.order)
            SheetOption<String>(
              value: key,
              label: ColorSetting.labelOf(key),
              swatch: AppTheme.effectivePrimary(
                ColorSetting.themeColor(key),
                brightness,
                contrast,
              ),
            ),
        ],
        onChanged: (String? key) => controller.setSeedKey(key!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeController t = context.watch<ThemeController>();
    final bool dark = t.isDark(context);

    return AppMenuGroup(<AppMenuEntry>[
      const AppMenuEntry(
        icon: AppIcons.knowledge,
        title: '财务小知识',
        subtitle: '边用边学',
      ),
      const AppMenuEntry(
        icon: AppIcons.exportData,
        title: '导出数据',
        subtitle: '迁移数据到外部',
      ),
      const AppMenuEntry(
        icon: AppIcons.importData,
        title: '导入数据',
        subtitle: '从外部迁移数据',
      ),
      AppMenuEntry(
        icon: AppIcons.palette,
        title: '主题',
        subtitle: '当前：${ColorSetting.labelOf(t.seedKey)}（点击选择）',
        onTap: () => unawaited(_openThemeSheet(context)),
      ),
      AppMenuEntry(
        icon: dark ? AppIcons.lightMode : AppIcons.darkMode,
        title: '外观',
        subtitle: dark ? '切换到日间' : '切换到夜间',
        onTap: () =>
            unawaited(context.read<ThemeController>().toggleMode(context)),
      ),
    ]);
  }
}
