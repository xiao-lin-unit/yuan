import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/icon/app_icon_badge.dart';
import 'package:yuan/components/image/app_image.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/parts/sheet_buttons.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/parts/sheet_selectors.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/service/image/image_ref.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/sheet/contents · 分类选择交互模式
/// 【实现功能】决定同一个 [CategoryPickerSheetContent] 的交互：
///   [single] 点任一格子/胶囊立即选中并关闭（记一笔支出选一个分类）；
///   [multiple] 点格子切换选中、底部「完成」才关闭（账户绑定支出类型）。
/// 【使用限制】只作用于本选择器，不改变候选项数据与图标；调用方按业务
///   场景选，不要把「多选」当单选后再自行截第一个值。
/// 【入参与结果】枚举常量，无入参；组件按它决定 `_onPick` 分支与是否渲染
///   完成按钮 / 已选胶囊段。
/// 【异常与调用方处理】不抛异常；未显式传时组件默认 [multiple]（兼容既有
///   账户绑定调用），新增支出功能必须显式写 [single]。
enum CategoryPickMode { single, multiple }

/// 【所属模块】components/sheet/contents · 分类网格数据契约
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

/// 【所属模块】components/sheet/contents · 分类选择网格（单选/多选可配置）
/// 【实现功能】「胶囊段 + 全部 N 个 + 4 列彩色图标网格 + 完成按钮」的分类
///   选择器。图标取自用户新增分类时选的图标（`AppIconBadge` 固定彩色）或
///   上传图片（`AppImageRef`），与分类管理列表同一套图标语言。
///   [mode] 决定交互：[CategoryPickMode.multiple] 点格子切换选中、点「完成」
///   返回集合；[CategoryPickMode.single] 点格子/胶囊立即返回并关闭，不渲染
///   完成按钮与已选胶囊段 —— 同一个组件同时服务「账户绑定支出类型」（多选）
///   与后续「记一笔支出选分类」（单选）。
/// 【使用限制】必须放在 `AppSheetShell.show` 的 child 里，或直接调用本类的
///   静态 [show] / [showOne]（内部用 `SheetActions.close` 返回结果，依赖
///   `SheetScope`）。`recent` 由调用方传，项目分类表刻意不存 use_count，
///   不传时不编造「最近使用」；多选模式改显示实时「已选」集合。
///   与 `CategorySheetContent`（账户四大类、点选即关、语义图标）用途不同，
///   不要互相替换。
/// 【入参与结果】[items] / [initialSelected] 必填；两种模式的 Sheet 结果
///   **统一为 `Set<T>?`**（单选返回只含一个元素的集合，用 [showOne] 可直接
///   拿到 `T?`）。下拉 / 点关闭按钮返回 null = 放弃修改，调用方必须判空后
///   再写库；[onConfirm] 在「完成」或单选点选时都会触发，拿到不可变集合。
/// 【异常与调用方处理】不抛异常；`SheetScope` 缺失时静默不返回
///   （`SheetActions.close` 内部保护），调用方拿不到结果应保持旧值、不写库。
///   取消 / null 不得当成「清空选择」；单选模式传入多个 [initialSelected]
///   时只保留第一个作为高亮项，不报错。
class CategoryPickerSheetContent<T extends Object> extends StatefulWidget {
  const CategoryPickerSheetContent({
    super.key,
    required this.items,
    required this.initialSelected,
    this.recent = const [],
    this.mode = CategoryPickMode.multiple,
    this.recentLabel = '最近使用',
    this.selectedLabel = '已选',
    this.allLabel = '全部',
    this.hint,
    this.confirmLabel = '完成',
    this.onConfirm,
  });

  /// 【所属模块】components/sheet/contents · 分类选择统一入口
  /// 【实现功能】装配 `SheetHeader`（标题 + 关闭按钮）与 [AppSheetShell.show]，
  ///   返回 `Future<Set<R>?>`；业务页不必各写一遍 header 装配。
  /// 【使用限制】必须在有 `Navigator` 的页面上下文调用；返回值必须 await。
  ///   [mode] 默认多选，单选场景必须显式传 [CategoryPickMode.single]
  ///   （或直接调用 [showOne]）。
  /// 【入参与结果】[items] / [initialSelected] 必填；[title] 默认「选择支出
  ///   分类」；[recent] 省略即空；[hint] 在单选且未传时补「点击分类即可完成
  ///   选择」。返回 null 表示放弃，非 null 为不可变集合（单选含 1 个元素）。
  /// 【异常与调用方处理】不抛异常；弹层被下拉关闭时返回 null，调用方保持旧
  ///   值即可。候选项为空时网格为空、仍可点「完成」返回空集合，调用方需自行
  ///   判断「空分类列表」是否允许保存，本入口不替业务层拦截。
  static Future<Set<R>?> show<R extends Object>(
    BuildContext context, {
    required List<CategoryPick<R>> items,
    required Set<R> initialSelected,
    List<CategoryPick<R>>? recent,
    CategoryPickMode mode = CategoryPickMode.multiple,
    String title = '选择支出分类',
    String? hint,
    String confirmLabel = '完成',
    ValueChanged<Set<R>>? onConfirm,
  }) {
    return AppSheetShell.show<Set<R>>(
      context,
      header: SheetHeader(
        title: title,
        centered: true,
        leading: const SheetCloseButton(),
      ),
      child: CategoryPickerSheetContent<R>(
        items: items,
        initialSelected: initialSelected,
        recent: recent ?? <CategoryPick<R>>[],
        mode: mode,
        hint: hint ??
            (mode == CategoryPickMode.single
                ? '点击分类即可完成选择'
                : null),
        confirmLabel: confirmLabel,
        onConfirm: onConfirm,
      ),
    );
  }

  /// 【所属模块】components/sheet/contents · 单选便利入口（记支出用）
  /// 【实现功能】固定 [CategoryPickMode.single]，把 `Set<R>?` 结果收敛成
  ///   `R?`，让「记一笔支出」这类场景不用自己拆集合。
  /// 【使用限制】只用于单选；多选场景用 [show]。返回 null = 放弃修改，
  ///   **不等于「清空分类」**，调用方不得据此写库。
  /// 【入参与结果】[items] / [initialSelected] 必填，[initialSelected]
  ///   传 `{当前分类id}` 或空集合；返回用户点中的那个 value。
  /// 【异常与调用方处理】不抛异常；`SheetScope` 缺失 / 下拉关闭均返回 null，
  ///   调用方保持原分类即可。
  static Future<R?> showOne<R extends Object>(
    BuildContext context, {
    required List<CategoryPick<R>> items,
    required Set<R> initialSelected,
    List<CategoryPick<R>>? recent,
    String title = '选择支出分类',
    String? hint,
    ValueChanged<Set<R>>? onConfirm,
  }) async {
    final Set<R>? result = await CategoryPickerSheetContent.show<R>(
      context,
      items: items,
      initialSelected: initialSelected,
      recent: recent,
      mode: CategoryPickMode.single,
      title: title,
      hint: hint,
      onConfirm: onConfirm,
    );
    if (result == null || result.isEmpty) return null;
    return result.first;
  }

  final List<CategoryPick<T>> items;
  final Set<T> initialSelected;
  final List<CategoryPick<T>> recent;
  final CategoryPickMode mode;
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

  bool get _isSingle => widget.mode == CategoryPickMode.single;

  @override
  void initState() {
    super.initState();
    // 单选只保留一个高亮项，避免调用方误传多个值时网格里全亮。
    _selected = _isSingle
        ? (widget.initialSelected.isEmpty
            ? <T>{}
            : <T>{widget.initialSelected.first})
        : Set<T>.of(widget.initialSelected);
  }

  void _toggle(T value) {
    setState(() {
      final Set<T> next = Set<T>.of(_selected);
      if (!next.remove(value)) next.add(value);
      _selected = next;
    });
  }

  /// 单选：点格子/胶囊立即定案并关闭，不等「完成」。
  void _chooseOne(T value) {
    final Set<T> result = Set<T>.unmodifiable(<T>{value});
    widget.onConfirm?.call(result);
    SheetActions.close<Set<T>>(context, result);
  }

  void _onPick(T value) => _isSingle ? _chooseOne(value) : _toggle(value);

  void _confirm() {
    final Set<T> result = Set<T>.unmodifiable(_selected);
    widget.onConfirm?.call(result);
    SheetActions.close<Set<T>>(context, result);
  }

  @override
  Widget build(BuildContext context) {
    // 图 2 的两段式格式：顶部胶囊段 + 「全部 N 个」网格。
    // 项目刻意不在分类表存 last_used_at / use_count（设计文档 10.5 要求由
    // 流水表聚合），记支出模块未开工前没有「最近使用」数据源；多选下用实时
    // 已选集合填这一段，点格子即时更新。调用方传了 recent 则优先显示。
    // 单选没有「已选集合」概念（点选即关），故只在多选下渲染该段。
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
            onToggle: _onPick,
          ),
          const SizedBox(height: AppSpacingSpec.gapSection),
        ] else if (!_isSingle && selectedPicks.isNotEmpty) ...<Widget>[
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
            onToggle: _onPick,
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
          onPick: _onPick,
        ),
        if (widget.hint != null) ...<Widget>[
          const SizedBox(height: AppSpacingSpec.gapSection),
          SheetCaption(text: widget.hint!, centered: true),
        ],
        // 单选点选即关，不需要第二个确认动作；多选才渲染完成按钮。
        if (!_isSingle) ...<Widget>[
          const SizedBox(height: AppSpacingSpec.gapLg),
          SheetGradientButton(
            label: '${widget.confirmLabel} · 已选 ${_selected.length} 个',
            onPressed: _confirm,
          ),
        ],
      ],
    );
  }
}

/// 4 列网格：宽度按 LayoutBuilder 折算，窄屏也不会横向溢出。
class _CategoryPickGrid<T extends Object> extends StatelessWidget {
  const _CategoryPickGrid({
    required this.items,
    required this.selected,
    required this.onPick,
  });

  final List<CategoryPick<T>> items;
  final Set<T> selected;
  final ValueChanged<T> onPick;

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
                  onTap: () => onPick(items[i].value),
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
