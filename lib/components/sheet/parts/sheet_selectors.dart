import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart' show AppDivider;
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/styles/color_math.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/app_fixed_colors.dart';

// ── 组件私有常量（只服务本文件）────────────────────────────────
const double _kTagHeight = 40;
const double _kTagHPadding = AppSpacingSpec.gapMd;
const double _kTagGap = AppSpacingSpec.gapXs;
const double _kOptionContainerRadius = AppRadiusSpec.hero;
const double _kOptionIconGap = AppSpacingSpec.gapMd;
const double _kOptionHPadding = AppSpacingSpec.gapMd;
const double _kTileGap = AppSpacingSpec.gapSm;
const double _kTileLabelGap = AppSpacingSpec.gapXs;

/// 胶囊标签组：选中项 primaryContainer 底 + onPrimaryContainer 文字 + 勾。
/// 复用在「编辑资料」的标签行与「分类选择」的最近使用行。
class SheetTagGroup<T> extends StatelessWidget {
  const SheetTagGroup({
    super.key,
    required this.tags,
    required this.selected,
    required this.onToggle,
  });

  final List<SheetTag<T>> tags;
  final Set<T> selected;
  final ValueChanged<T> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final text = SheetText.of(context);
    return Wrap(
      spacing: _kTagGap,
      runSpacing: _kTagGap,
      children: <Widget>[
        for (final tag in tags)
          _TagPill(
            label: tag.label,
            selected: selected.contains(tag.value),
            tint: p.selectedTint,
            plainTint: p.unselectedTint,
            selectedStyle: text.chipLabelSelected,
            plainStyle: text.chipLabel,
            onTap: () => onToggle(tag.value),
          ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.label,
    required this.selected,
    required this.tint,
    required this.plainTint,
    required this.selectedStyle,
    required this.plainStyle,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color tint;
  final Color plainTint;
  final TextStyle selectedStyle;
  final TextStyle plainStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? tint : plainTint,
      borderRadius: BorderRadius.circular(AppSheetRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSheetRadius.pill),
        onTap: onTap,
        child: Container(
          height: _kTagHeight,
          padding: const EdgeInsets.symmetric(horizontal: _kTagHPadding),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (selected) ...<Widget>[
                Icon(
                  AppIcons.check,
                  size: AppIconSize.small,
                  color: selectedStyle.color,
                ),
                const SizedBox(width: AppSpacingSpec.gapXxs),
              ],
              Text(
                label,
                style: selected ? selectedStyle : plainStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 单选列表：一个圆角容器包住若干行，选中行 primaryContainer 底 +
/// 实心对勾圆，未选行右侧空心圈，行间 1dp 发丝线。
class SheetOptionList<T> extends StatelessWidget {
  const SheetOptionList({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<SheetOption<T>> options;
  final T? value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final text = SheetText.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(_kOptionContainerRadius),
      child: Container(
        decoration: BoxDecoration(
          color: p.glassColor,
          borderRadius: BorderRadius.circular(_kOptionContainerRadius),
          border: AppBorderSpec.outlineOf(p.cs, color: p.glassBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < options.length; i++) ...<Widget>[
              _OptionRow<T>(
                option: options[i],
                selected: options[i].value == value,
                p: p,
                text: text,
                onTap: () => onChanged(options[i].value),
              ),
              if (i < options.length - 1)
                AppDivider(
                  // height 是分隔线占用的总空间，保持 1dp 呼吸；
                  // thickness 走全局发丝线，颜色由 AppStroke 派生。
                  height: 1,
                  thickness: AppBorderSpec.hairline,
                  color: p.dividerColor,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionRow<T> extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.p,
    required this.text,
    required this.onTap,
  });

  final SheetOption<T> option;
  final bool selected;
  final SheetPalette p;
  final SheetText text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? p.selectedTint : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: AppSheetSize.optionRowHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _kOptionHPadding,
            ),
            child: Row(
              children: <Widget>[
                _OptionLeading(option: option, selected: selected, p: p),
                const SizedBox(width: _kOptionIconGap),
                Expanded(
                  child: Text(
                    option.label,
                    style: selected
                        ? text.optionLabelCompactSelected
                        : text.optionLabelCompact,
                  ),
                ),
                Icon(
                  selected
                      ? AppIcons.radioChecked
                      : AppIcons.radioUnchecked,
                  size: AppSheetSize.optionRadioSize,
                  color: selected
                      ? AppColorSpec.global(context).primary
                      : p.mutedText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 选项行的 leading：有代表色就画色点，否则画语义图标。
///
/// 色点尺寸 / 描边 / 选中环全部来自全局令牌与 [SheetPalette]，
/// 使用方只提供「这个选项代表什么颜色」这一份数据。
class _OptionLeading<T> extends StatelessWidget {
  const _OptionLeading({
    required this.option,
    required this.selected,
    required this.p,
  });

  final SheetOption<T> option;
  final bool selected;
  final SheetPalette p;

  @override
  Widget build(BuildContext context) {
    final Color? swatch = option.swatch;
    if (swatch != null) {
      return Container(
        width: AppSheetSize.optionSwatchSize,
        height: AppSheetSize.optionSwatchSize,
        decoration: BoxDecoration(
          color: swatch,
          shape: BoxShape.circle,
          border: AppBorderSpec.outlineOf(
            p.cs,
            // 按 WCAG 相对亮度自动选黑/白：8 个种子色深浅不一，
            // 固定白环在浅色上会糊掉，固定黑环在深色上又看不清。
            color: selected
                ? ColorMath.onColorFor(swatch)
                : p.dividerColor.withValues(alpha: AppOpacity.outline),
            width: selected
                ? AppBorderSpec.emphasis
                : AppBorderSpec.hairline,
          ),
          // A 标准：无光晕。
        ),
      );
    }
    return Icon(
      option.icon!,
      size: AppIconSize.medium,
      color: selected
          ? AppColorSpec.global(context).primary
          : p.mutedText,
    );
  }
}

/// 分类网格：圆角方形中性底 + 单色图标 + 下方文字，
/// 选中项 primaryContainer 底 + 反色图标，无光晕。
class SheetCategoryGrid<T> extends StatelessWidget {
  const SheetCategoryGrid({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.columns = AppSheetSize.categoryColumns,
  });

  final List<SheetCategory<T>> categories;
  final T? selected;
  final ValueChanged<T> onSelected;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final text = SheetText.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double tileWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth - (columns - 1) * _kTileGap) / columns
            : AppSheetSize.categoryTileSize;
        return Wrap(
          spacing: _kTileGap,
          runSpacing: _kTileGap,
          children: <Widget>[
            for (var i = 0; i < categories.length; i++)
              SizedBox(
                width: tileWidth,
                child: _CategoryTile<T>(
                  category: categories[i],
                  index: i,
                  selected: categories[i].value == selected,
                  p: p,
                  text: text,
                  onTap: () => onSelected(categories[i].value),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryTile<T> extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.index,
    required this.selected,
    required this.p,
    required this.text,
    required this.onTap,
  });

  final SheetCategory<T> category;
  final int index;
  final bool selected;
  final SheetPalette p;
  final SheetText text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 统一配置标准：全局色由规格层发放，图标色对走「固定色」组。
    // 同一个 IconData 永远拿到同一组写死色对，换主题 / 切明暗都不变。
    final ColorScheme cs = AppColorSpec.global(context);
    final FixedIconPalette fixed = AppColorSpec.fixedIcon(
      category.icon,
      index: index,
    );
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: AppSheetSize.categoryTileSize,
            height: AppSheetSize.categoryTileSize,
            decoration: BoxDecoration(
              color: fixed.background,
              borderRadius: BorderRadius.circular(AppSheetRadius.tile),
              // 显隐由本组件自己决定：选中才画一圈高对比主题色描边，
              // 未选不画；彩色底与彩色图标在两种状态下都保持可见。
              border: selected
                  ? AppBorderSpec.outlineOf(
                      cs,
                      color: cs.primary,
                      width: AppBorderSpec.emphasis,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: Icon(
              category.icon,
              size: AppSheetSize.categoryIconSize,
              color: fixed.foreground,
            ),
          ),
          const SizedBox(height: _kTileLabelGap),
          Text(
            category.label,
            textAlign: TextAlign.center,
            // 六字标签在窄列里曾经被拆成「流动资金账 / 户」；限制两行并
            // 省略，配合 12px 字号后正常情况就是一行。
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: selected
                ? text.categoryLabelSelected
                : text.categoryLabel,
          ),
        ],
      ),
    );
  }
}
