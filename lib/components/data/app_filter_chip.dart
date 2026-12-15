import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/theme_tokens.dart' as tk;

import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/data · 业务展示族（全软件唯一快筛标签组件）
/// 【实现功能】前导图标 + 文案 + 计数的受控快筛标签；外观对齐账户详情页原先的 `ChoiceChip`（32dp 高、10dp 圆角、无描边、labelLarge、14dp 小图标），选中态改为 `ColorScheme.primary / onPrimary` 高对比组合。账户首页、账户详情页、资债页三处共用本组件。
/// 【使用限制】受控：`selected` / `onSelected` 由调用方持有，组件不保存状态；文案与计数由调用方分两个参数传入，不要自己拼成 `'标签 3'` 再塞进 `label`；`count == null` 时只显示 label。不用于分段 Tabs（那是 `AppChoiceTabs`）。
/// 【入参与结果】`AppFilterChip({icon, label, count, selected, onSelected})` 返回 Widget；`icon` 可空；`onSelected` 为无参 VoidCallback，点击即触发（不再回传 bool）。
/// 【异常与调用方处理】不抛异常；未注册 `AppThemeTokens` 扩展时按明暗回退到 `surfaceContainerLow/High`，调用方无需处理；`onSelected` 内异常由调用方自行 try/catch。
///
/// ── 为什么统一到这一个组件 ────────────────────────────────────
/// 改造前：账户首页用 `AppFilterChip`（自绘 40dp、8dp 圆角、1dp 描边、
/// `primaryContainer` 选中）；账户详情页与资债页用原生 `ChoiceChip`
/// （32dp、10dp 圆角、无描边、全局 chipTheme 淡蓝选中）。两套尺寸、圆角、
/// 描边、字阶、选中色全不一样，改一处要改三处。
///
/// 现在三处都调本组件：外观参数取自详情页那套**项目视觉微调令牌**
/// （`AppComponentSize.chipHeight` / `AppRadiusSpec.small` / `AppIconSize.small`），
/// 所以看起来仍是详情页的 ChoiceChip；只有选中色换成主题色里对比度最高的
/// `primary + onPrimary`——`ColorScheme` 保证二者对比度，8 套种子 × 日夜
/// 都成立，且与上一轮底导 tab 的选中口径一致。
///
/// 前景按状态切换是自绘相对原生 `ChoiceChip` 的关键优势：`ChipThemeData`
/// 的 `labelStyle` 不是状态属性，原生 chip 无法在「饱和主色底」上把文字
/// 单独切成 `onPrimary`，会变成主色底 + 深色字；这里一行分支即可。
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    this.icon,
    required this.label,
    this.count,
    required this.selected,
    required this.onSelected,
  });

  final IconData? icon;
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);

    // 未选底色与详情页全局 chipTheme 的 base 同源（AppThemeTokens.card）：
    // 亮色 surfaceContainerLow / 暗色 surfaceContainerHigh。
    // 扩展没注册时按明暗兜底，保证无 ThemeExtension 的预览/测试环境也正常。
    final tk.AppThemeTokens? tokens =
        theme.extension<tk.AppThemeTokens>();
    final Color unselectedBg = tokens?.card ??
        (cs.brightness == Brightness.dark
            ? cs.surfaceContainerHigh
            : cs.surfaceContainerLow);

    // 选中 = 饱和主题色 + 反色前景（ColorScheme 保证对比度最高的一对）。
    final Color bg = selected ? cs.primary : unselectedBg;
    final Color fg = selected ? cs.onPrimary : cs.onSurface;
    final Color iconColor = selected ? cs.onPrimary : cs.onSurfaceVariant;
    final String text = count == null ? label : '$label $count';

    return Semantics(
      selected: selected,
      button: true,
      label: text,
      child: GestureDetector(
        onTap: onSelected,
        child: Container(
          height: tk.AppComponentSize.chipHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
          decoration: BoxDecoration(
            color: bg,
            // 详情页 ChoiceChip 的 `side: BorderSide.none`：不画描边。
            // 圆角取项目微调档 10dp，不是组件库规范档 8dp；取数一律走 AppRadiusSpec（硬-21）。
            borderRadius: BorderRadius.circular(AppRadiusSpec.small),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                // 原生 ChoiceChip 的 avatar 被 chipTheme 的
                // `avatarBoxConstraints` 固定成 24dp 宽槽，图标 14dp 居中。
                // 这里复刻同一槽宽，三处 chip 与改造前逐像素对齐。
                SizedBox(
                  width: tk.AppComponentSize.chipAvatar,
                  child: Center(
                    child: Icon(icon!,
                        size: tk.AppIconSize.small, color: iconColor),
                  ),
                ),
                // 对齐全局 chipTheme 的 labelPadding（xxs = 4dp）。
                const SizedBox(width: AppSpacingSpec.gapXxs),
              ],
              Text(
                text,
                style: theme.textTheme.labelLarge?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
