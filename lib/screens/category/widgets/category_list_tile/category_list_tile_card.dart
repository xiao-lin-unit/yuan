part of '../category_list_tile.dart';
class CategoryListTile extends StatelessWidget {
  const CategoryListTile({
    super.key,
    required this.record,
    required this.displayIndex,
    required this.dragIndex,
    required this.onEdit,
    required this.onToggleHidden,
    required this.onOrderTap,
    required this.onDelete,
  });

  final CategoryRecord record;

  /// 页面上显示的第几位（1-based），原型里的排序按钮文案。
  final int displayIndex;

  /// 传给 ReorderableDragStartListener 的列表下标。
  final int dragIndex;

  final VoidCallback onEdit;
  final VoidCallback onToggleHidden;
  final VoidCallback onOrderTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    final text = context.appText;

    return Opacity(
      opacity: record.hidden ? _kHiddenOpacity : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
        child: Container(
          decoration: AppDecorations.item(context),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacingSpec.gapSm,
            vertical: AppSpacingSpec.gapSm,
          ),
          child: Row(
            children: <Widget>[
              ReorderableDragStartListener(
                index: dragIndex,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacingSpec.gapXxs,
                  ),
                  child: Icon(
                    AppIcons.dragHandle,
                    size: AppIconSize.medium,
                    color: AppColorSpec.component(context).onChipIdle,
                  ),
                ),
              ),
              const SizedBox(width: _kCardGap),
              GestureDetector(
                onTap: onEdit,
                child: _Leading(record: record),
              ),
              const SizedBox(width: _kCardGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // ① 名称：独占一行，保证始终可见
                    Text(
                      record.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.menuTitle,
                    ),
                    const SizedBox(height: AppSpacingSpec.gapXxs),
                    // ② 排序 + 徽章：Wrap 自动折行，不再横向溢出
                    Wrap(
                      spacing: AppSpacingSpec.gapXxs,
                      runSpacing: AppSpacingSpec.gapXxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          '排序 ${displayIndex + 1}',
                          style: text.caption,
                        ),
                        _Badge(
                          label: record.preset ? '预设' : '自定义',
                          background: record.preset
                              ? AppColorSpec.component(context).badge
                              : AppColorSpec.component(context).primaryContainer,
                          foreground: record.preset
                              ? AppColorSpec.component(context).onChipIdle
                              : AppColorSpec.component(context).onPrimaryContainer,
                        ),
                        if (record.hidden)
                          _Badge(
                            label: '已隐藏',
                            background: cs.tertiaryContainer,
                            foreground: cs.onTertiaryContainer,
                          ),
                        if (record.kind == CategoryKind.expense &&
                            record.necessity != CategoryNecessity.unset)
                          _Badge(
                            label: record.necessity.label,
                            background: AppColorSpec.component(context).primaryContainer,
                            foreground: AppColorSpec.component(context).onPrimaryContainer,
                          ),
                        if (record.kind == CategoryKind.income &&
                            record.stability != CategoryStability.unset)
                          _Badge(
                            label: record.stability.label,
                            background: cs.tertiaryContainer,
                            foreground: cs.onTertiaryContainer,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacingSpec.gapXxs),
              _MiniAction(
                label: '${displayIndex + 1}',
                onTap: onOrderTap,
                tooltip: '填序号改排序',
              ),
              _MiniAction(
                label: record.hidden ? '已隐藏' : '在用',
                onTap: onToggleHidden,
                emphasized: !record.hidden,
                tooltip: record.hidden ? '恢复显示' : '隐藏',
              ),
              _MiniAction(
                label: '编辑',
                onTap: onEdit,
                tooltip: '编辑分类',
              ),
              _MiniAction(
                label: record.preset ? '×' : '删',
                onTap: onDelete,
                danger: !record.preset,
                tooltip: record.preset ? '预设分类不能删除' : '删除分类',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 圆形分类图标：内置矢量 / 上传图片 / 名称首字三种形态。
///
/// 原型里右下角有个相机角标，按本轮需求删除：整个图标就是一块干净的圆，
/// 点它照旧打开编辑器（点击热区由外层 GestureDetector 提供）。