import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/icon/app_icon_badge.dart';
import 'package:yuan/components/image/app_image.dart';
import 'package:yuan/components/sheet/parts/sheet_buttons.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/parts/sheet_selectors.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/sheet/contents · 分类多选网格数据契约
/// 【实现功能】描述一个候选项「值 + 名称 + 用户添加分类时所用的图标」：内置
///   矢量图标走 [icon]、上传图片走 [image]、坏数据兜底走 [fallbackText]。
///   业务层把 `CategoryRecord.icon` 映射成本对象，组件层不反向依赖数据库。
/// 【使用限制】[icon] 与 [image] 至多一个有效；两者都为空时显示文字兜底。
///   本类只描述数据，不含任何颜色 / 字号 / 间距，视觉全部由通用零件负责。
/// 【入参与结果】[value] 必填且在同一批候选项里唯一（多选集合按它去重）；
///   [label] 必填；构造为常量，不可变，不做运行时校验。
/// 【异常与调用方处理】不抛异常；调用方需自行保证 [value] 唯一，重复值会让
///   网格里两格同时高亮，本组件不替业务层去重或报错。
@immutable
class CategoryPick<T extends Object> {
  const CategoryPick({
    required this.value,
    required this.label,
    this.icon,
    this.image,
    this.fallbackText = '·',
  });

  final T value;
  final String label;
  final IconData? icon;
  final ImageRef? image;
  final String fallbackText;
}

/// 【所属模块】components/sheet/contents · 分类多选网格（类型选择组件）
/// 【实现功能】「最近使用胶囊 + 全部 N 个 + 4 列彩色图标网格 + 完成按钮」的
///   多选选择器。图标取自用户新增分类时选的图标（`AppIconBadge` 固定彩色）
///   或上传图片（`AppImageRef`），与分类管理列表同一套图标语言；点击格子
///   切换选中、不关闭，点「完成」把选中集合作为 Sheet 结果返回。
/// 【使用限制】必须放在 `AppSheetShell.show` 的 child 里（内部用
///   `SheetActions.close` 返回结果，依赖 `SheetScope`）；它是多选组件，
///   与单选即关闭的 `CategorySheetContent` 不可混用。`recent` 由调用方传，
///   不传时顶部胶囊段自动显示实时「已选」集合，不自行编造最近使用数据。
/// 【入参与结果】[items] 必填、[initialSelected] 必填；`show` 返回
///   `Future<Set<T>?>`，下拉 / 点关闭按钮返回 null（视为放弃修改），点
///   「完成」返回不可变 `Set<T>`。调用方必须 `await` 并判空后再写库。
/// 【异常与调用方处理】不抛异常；`SheetScope` 缺失时完成按钮静默不返回
///   （`SheetActions.close` 内部保护），调用方拿不到结果应保持旧值、不写库。
///   取消 / 返回的 null 不得当成「清空选择」处理。
class CategoryPickerSheetContent<T extends Object> extends StatefulWidget {
  const CategoryPickerSheetContent({
    super.key,
    required this.items,
    required this.initialSelected,
    this.recent = const [],
    this.recentLabel = '最近使用',
    this.selectedLabel = '已选',
    this.allLabel = '全部',
    this.hint,
    this.confirmLabel = '完成',
    this.onConfirm,
  });

  final List<CategoryPick<T>> items;
  final Set<T> initialSelected;
  final List<CategoryPick<T>> recent;
  final String recentLabel;
  final String selectedLabel;
  final String allLabel;
  final String? hint;
  final String confirmLabel;
  final ValueChanged<Set<T>>? onConfirm;

  @override
  State<CategoryPickerSheetContent<T>> createState() =>
      _CategoryPickerSheetContentState<T>();
}

class _CategoryPickerSheetContentState<T extends Object>
    extends State<CategoryPickerSheetContent<T>> {
  late Set<T> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<T>.of(widget.initialSelected);
  }

  void _toggle(T value) {
    setState(() {
      final Set<T> next = Set<T>.of(_selected);
      if (!next.remove(value)) next.add(value);
      _selected = next;
    });
  }

  void _confirm() {
    final Set<T> result = Set<T>.unmodifiable(_selected);
    widget.onConfirm?.call(result);
    SheetActions.close<Set<T>>(context, result);
  }

  @override
  Widget build(BuildContext context) {
    // 图 2 的两段式格式：顶部胶囊段 + 「全部 N 个」网格。
    // 项目刻意不在分类表存 last_used_at / use_count（设计文档 10.5 要求由
    // 流水表聚合），记支出模块未开工前没有「最近使用」数据源；此时用**实时
    // 已选集合**填这一段，点格子即时更新，格式一致且数据真实。调用方传了
    // recent 则优先显示真正的「最近使用」。
    final List<CategoryPick<T>> selectedPicks = widget.items
        .where((CategoryPick<T> p) => _selected.contains(p.value))
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (widget.recent.isNotEmpty) ...<Widget>[
          SheetSectionLabel(label: widget.recentLabel),
          const SizedBox(height: AppSpacingSpec.gapSm),
          SheetTagGroup<T>(
            tags: <SheetTag<T>>[
              for (final CategoryPick<T> c in widget.recent)
                SheetTag<T>(value: c.value, label: c.label),
            ],
            selected: _selected,
            onToggle: _toggle,
          ),
          const SizedBox(height: AppSpacingSpec.gapSection),
        ] else if (selectedPicks.isNotEmpty) ...<Widget>[
          SheetSectionLabel(
            label: widget.selectedLabel,
            count: '${selectedPicks.length} 个',
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          SheetTagGroup<T>(
            tags: <SheetTag<T>>[
              for (final CategoryPick<T> c in selectedPicks)
                SheetTag<T>(value: c.value, label: c.label),
            ],
            selected: _selected,
            onToggle: _toggle,
          ),
          const SizedBox(height: AppSpacingSpec.gapSection),
        ],
        SheetSectionLabel(
          label: widget.allLabel,
          count: '${widget.items.length} 个',
        ),
        const SizedBox(height: AppSpacingSpec.gapMd),
        _CategoryPickGrid<T>(
          items: widget.items,
          selected: _selected,
          onToggle: _toggle,
        ),
        if (widget.hint != null) ...<Widget>[
          const SizedBox(height: AppSpacingSpec.gapSection),
          SheetCaption(text: widget.hint!, centered: true),
        ],
        const SizedBox(height: AppSpacingSpec.gapLg),
        SheetGradientButton(
          label: '${widget.confirmLabel} · 已选 ${_selected.length} 个',
          onPressed: _confirm,
        ),
      ],
    );
  }
}

/// 4 列网格：宽度按 LayoutBuilder 折算，窄屏也不会横向溢出。
class _CategoryPickGrid<T extends Object> extends StatelessWidget {
  const _CategoryPickGrid({
    required this.items,
    required this.selected,
    required this.onToggle,
  });

  final List<CategoryPick<T>> items;
  final Set<T> selected;
  final ValueChanged<T> onToggle;

  @override
  Widget build(BuildContext context) {
    const int columns = AppSheetSize.categoryColumns;
    const double gap = AppSpacingSpec.gapSm;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double tileWidth = constraints.hasBoundedWidth
            ? (constraints.maxWidth - (columns - 1) * gap) / columns
            : AppSheetSize.categoryTileSize;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: tileWidth,
                child: _CategoryPickTile<T>(
                  item: items[i],
                  selected: selected.contains(items[i].value),
                  onTap: () => onToggle(items[i].value),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryPickTile<T extends Object> extends StatelessWidget {
  const _CategoryPickTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CategoryPick<T> item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 统一配置标准：全局色 / 特殊位置色 / 组件色 / 线宽 / 圆角 / 留白
    // 一律从 styles/spec 取，组件不写角色色与魔法数。
    final AppSpecialColors special = AppColorSpec.special(context);
    final AppComponentColors component = AppColorSpec.component(context);
    // 图标外圈留 12dp 给选中描边，内圈 44dp 与分类列表 36dp 同一套语言。
    const double inner = AppSheetSize.categoryTileSize - AppSpacingSpec.gapSm;

    final Widget fallback = Container(
      width: inner,
      height: inner,
      alignment: Alignment.center,
      color: component.badge,
      child: Text(
        item.fallbackText,
        style: context.appText.caption.copyWith(color: component.onChipIdle),
      ),
    );

    final Widget core = item.icon != null
        ? AppIconBadge(
            icon: item.icon!,
            toneKey: item.label,
            size: inner,
            iconSize: AppSheetSize.categoryIconSize,
          )
        : item.image != null
            ? AppImageRef(
                ref: item.image,
                size: inner,
                shape: ImageShape.circle,
                placeholder: fallback,
              )
            : fallback;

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
              shape: BoxShape.circle,
              // 显隐由本组件自己控制：选中才画一圈高对比主题色描边。
              border: selected
                  ? Border.all(
                      color: special.selectedIcon,
                      width: AppBorderSpec.emphasis,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: SizedBox(
              width: inner,
              height: inner,
              child: ClipOval(child: core),
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            item.label,
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: context.appText.caption.copyWith(color: component.onCard),
          ),
        ],
      ),
    );
  }
}
