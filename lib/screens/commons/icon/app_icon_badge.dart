import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/app_icon_tone.dart';

import '../../../styles/theme_tokens.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const double _kBadgeSize = 36;

/// 全软件统一的图标徽章。
///
/// 【本轮 A 标准】去掉 12 色相环 / 双色渐变 / 光晕，改成
/// `surfaceContainerHighest` 中性底 + `onSurfaceVariant` 单色图标。
/// 换主题 / 切明暗自动跟随，不再出现「粉色主题下一屏彩虹」。
///
/// [tone] / [toneKey] / [index] / [emphasis] 仍保留在签名里，
/// 8 个调用方（含分类列表、分类图标网格）**零改动**；只是本组件
/// 不再消费色对计算结果。想回退旧彩色徽章，恢复本文件即可。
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
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: Icon(
          icon,
          size: iconSize ?? AppIconSize.badge,
          color: cs.onSurfaceVariant,
        ),
      ),
    );
  }
}
