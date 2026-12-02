import 'package:material_ui/material_ui.dart';

import '../../../styles/app_typography.dart';
import '../../../styles/theme_tokens.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const double _kTrailingGap = 6;
const double _kTrailingIconSize = AppIconSize.small;

/// 公共分组标题：统一所有分区的上下留白与文字层级。
///
/// 【本轮 A 标准】去掉 28dp 彩色渐变圆底与 12 色相环，尾图标统一
/// `onSurfaceVariant` 单色、不铺底。色值只从 ColorScheme 取。
/// [toneKey] 保留在签名里（调用方零改动），本组件不再消费。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.toneKey,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final Widget? trailing;

  /// 右侧文字动作（功能页的「显示已隐藏」「全部 ›」等）。
  /// 与 [trailing] 图标可并存；两者都不传时就是纯标题行。
  /// 这是构造期传入的静态数据，组件不持有任何状态。
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 可选语义标识；不传时按 [title] 自动映射。
  final String? toneKey;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget? trailingWidget;
    if (trailing != null) {
      trailingWidget = IconTheme(
        data: IconThemeData(
          size: _kTrailingIconSize,
          color: cs.onSurfaceVariant,
        ),
        child: trailing!,
      );
    }

    Widget? actionWidget;
    if (actionLabel != null && onAction != null) {
      actionWidget = TextButton(
        onPressed: onAction,
        style: TextButton.styleFrom(
          minimumSize: const Size(kMinTapTarget, kMinTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        ),
        child: Text(
          actionLabel!,
          style: context.appText.menuSubtitle.copyWith(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppLayout.sectionHeaderTop,
        AppSpacing.md,
        AppLayout.sectionHeaderBottom,
      ),
      child: Row(
        children: [
          Text(title, style: context.appText.sectionHeader),
          if (trailingWidget != null) ...[
            const SizedBox(width: _kTrailingGap),
            trailingWidget,
          ],
          if (actionWidget != null)
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: actionWidget,
              ),
            ),
        ],
      ),
    );
  }
}
