import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/app_fixed_colors.dart';
import 'package:yuan/styles/app_icon_tone.dart';

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const double _kBadgeSize = 36;

/// 全软件统一的图标徽章。
///
/// 【本轮：固定彩色】按「图标语义 / IconData 码点」查 [AppFixedColors]
/// 的写死色对：饱和前景 + 同色相浅底。**不读** `ColorScheme`、不读 seed、
/// 不判断明暗，换 8 套主题 / 切深色，图标颜色都不变。
///
/// [tone] / [toneKey] / [index] / [emphasis] 仍保留在签名里，8 个调用方
/// （含分类列表、分类图标网格）**零改动**；其中 `toneKey` / `index` 现在
/// 用于取固定色，`tone` / `emphasis` 保持兼容但不再消费——避免把主题派生的
/// Color 重新引入，破坏「不再跟随系统颜色」。
///
/// 想回退中性版：把本文件改回「中性表面色 + 中性前景图标」即可，
/// 调用方仍不用动。
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.tone,
    this.size = _kBadgeSize,
    this.iconSize,
    this.emphasis = AppIconEmphasis.tonal,
    this.toneKey,
    this.index = 0,
  });

  final IconData icon;
  final Color? tone;
  final String? toneKey;
  final int index;
  final double size;
  final double? iconSize;
  final AppIconEmphasis emphasis;

  @override
  Widget build(BuildContext context) {
    // 固定色：同一个 IconData 永远拿到同一组色，列表重排 / 换主题都不跳。
    final FixedIconPalette fixed = AppFixedColors.forIcon(
      icon,
      key: toneKey,
      index: index,
    );
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fixed.background,
          borderRadius: BorderRadius.circular(AppRadiusSpec.small),
        ),
        child: Icon(
          icon,
          size: iconSize ?? AppIconSize.badge,
          color: fixed.foreground,
        ),
      ),
    );
  }
}
