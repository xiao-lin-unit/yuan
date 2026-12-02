import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/parts/sheet_selectors.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 原型 ⑥「分类网格」：「最近使用」胶囊 + 「全部 / N 个」小标题 +
/// 4 列固定彩色图标网格 + 底部提示。
///
/// 标题/副标题/关闭按钮由调用方**静态**传给
/// `AppSheetShell.show(header: SheetHeader(title: ..., trailing: SheetCloseButton()))`，
/// 由壳固定在顶端；本组件只渲染会滚动的内容部分。
///
/// 点击任一分格即完成选择（原型提示「点击分类即可完成选择」），
/// 不需要额外主按钮；选中项由组件内部持有并立即外抛 + 关闭。
/// 图标颜色由 `AppColorSpec.fixedIcon(icon, index:)` 从写死色表取「饱和
/// 前景 + 同色相浅底」，不读 ColorScheme / seed / 明暗，换 8 套主题都不变。
/// 选中态只额外加一圈 `cs.primary` 描边，不覆盖彩色。
class CategorySheetContent<T> extends StatefulWidget {
  const CategorySheetContent({
    super.key,
    required this.categories,
    this.recent = const [],
    this.recentLabel = '最近使用',
    this.allLabel = '全部',
    this.hint,
    this.initialSelected,
    this.onSelected,
  });

  final List<SheetCategory<T>> categories;
  final List<SheetCategory<T>> recent;
  final String recentLabel;
  final String allLabel;
  final String? hint;
  final T? initialSelected;
  final ValueChanged<T>? onSelected;

  @override
  State<CategorySheetContent<T>> createState() =>
      _CategorySheetContentState<T>();
}

class _CategorySheetContentState<T> extends State<CategorySheetContent<T>> {
  T? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected;
  }

  void _choose(T value) {
    setState(() => _selected = value);
    widget.onSelected?.call(value);
    SheetActions.close<T>(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (widget.recent.isNotEmpty) ...<Widget>[
          SheetSectionLabel(label: widget.recentLabel),
          const SizedBox(height: AppSpacingSpec.gapSm),
          SheetTagGroup<T>(
            tags: <SheetTag<T>>[
              for (final c in widget.recent)
                SheetTag<T>(value: c.value, label: c.label),
            ],
            selected: <T>{
              if (_selected != null) _selected as T,
            },
            onToggle: _choose,
          ),
        ],
        // 有「最近使用」时这里充当 tags → all 的间距；没有时壳的
        // 固定留白已经承担 header → all，不再重复加 20dp。
        if (widget.recent.isNotEmpty)
          const SizedBox(height: AppSheetSize.sectionGap),
        SheetSectionLabel(
          label: widget.allLabel,
          count: '${widget.categories.length} 个',
        ),
        const SizedBox(height: AppSpacingSpec.gapMd),
        SheetCategoryGrid<T>(
          categories: widget.categories,
          selected: _selected,
          onSelected: _choose,
        ),
        if (widget.hint != null) ...<Widget>[
          const SizedBox(height: AppSheetSize.sectionGap),
          SheetCaption(text: widget.hint!, centered: true),
        ],
      ],
    );
  }
}
