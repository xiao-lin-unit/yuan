part of '../category_list_tile.dart';
class _Leading extends StatelessWidget {
  const _Leading({required this.record});

  final CategoryRecord record;

  @override
  Widget build(BuildContext context) {
    final Widget core = switch (record.icon.kind) {
      CategoryIconKind.image when record.icon.imageRef != null => AppImageRef(
          ref: record.icon.imageRef,
          size: _kTileIconSize,
          shape: ImageShape.circle,
          placeholder: _TextFallback(record: record),
        ),
      CategoryIconKind.icon => AppIconBadge(
          icon: AppIcons.categoryIcon(record.icon.value),
          size: _kTileIconSize,
          iconSize: _kTileIconGlyph,
          toneKey: record.name,
        ),
      _ => _TextFallback(record: record),
    };

    return SizedBox(
      width: _kTileIconSize,
      height: _kTileIconSize,
      child: ClipOval(child: core),
    );
  }
}

class _TextFallback extends StatelessWidget {
  const _TextFallback({required this.record});

  final CategoryRecord record;

  @override
  Widget build(BuildContext context) {
    // final cs = AppColorSpec.global(context);
    final String label = record.icon.value.isNotEmpty
        ? record.icon.value
        : (record.name.isEmpty ? '·' : record.name.substring(0, 1));
    return Container(
      width: _kTileIconSize,
      height: _kTileIconSize,
      alignment: Alignment.center,
      color: AppColorSpec.component(context).badge,
      child: Text(label, style: context.appText.caption),
    );
  }
}

/// 小徽章（预设 / 已隐藏 / 必须花的…）。颜色全由调用方从 ColorScheme 取。
class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapXs,
          vertical: 1,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadiusSpec.sheet),
        ),
        child: Text(
          label,
          style: AppTypography.labelSmall.copyWith(color: foreground),
        ),
      );
}

/// 操作区的小按钮。原型是灰底圆角小方块；这里用 surfaceContainerHighest
/// 随明暗自动取色，强调态用 primaryContainer，危险态用 error 色。
class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.label,
    required this.onTap,
    required this.tooltip,
    this.emphasized = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback onTap;
  final String tooltip;
  final bool emphasized;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    final Color background = emphasized
        ? AppColorSpec.component(context).primaryContainer
        : AppColorSpec.component(context).badge;
    final Color foreground = danger
        ? cs.error
        : emphasized
            ? AppColorSpec.component(context).onPrimaryContainer
            : AppColorSpec.component(context).onChipIdle;
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacingSpec.gapXxs),
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: _kMiniActionMinWidth,
              minHeight: _kMiniActionHeight,
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapXs),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadiusSpec.small),
            ),
            child: Text(
              label,
              style: AppTypography.labelSmall.copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
