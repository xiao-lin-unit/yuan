part of '../category_editor_sheet.dart';
Future<void> showCategoryEditorSheet(
  BuildContext context, {
  required CategoryKind kind,
  required CategoryController controller,
  CategoryRecord? category,
}) async {
  final CategoryRecord? editing = category;

  // ① 排序号：新增排末尾，编辑取当前位置（1-based）
  final List<CategoryRecord> siblings =
      controller.managed(kind, includeHidden: true);
  final int displayOrder = editing == null
      ? siblings.length + 1
      : siblings.indexWhere((CategoryRecord r) => r.id == editing.id) + 1;

  // ②③④ 与 showEditProfileSheet 逐行同构
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editing == null
          ? (kind == CategoryKind.expense ? '新增支出分类' : '新增收入分类')
          : '编辑分类',
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _saveCategory(
        controller: controller,
        kind: kind,
        category: editing,
        fallbackOrder: displayOrder,
        values: values,
      ),
      items: <SheetFormItem>[
        // ① 名称：单行 + 8 字上限 + 清除按钮 + 非空/重名校验
        SheetFormSingleLineTextItem(
          key: 'name',
          label: '分类名称',
          isRequired: true,
          initialValue: editing?.name ?? '',
          hint: _kNameHint,
          maxLength: _kNameMaxLength,
          showClearButton: true,
          validator: (String value) {
            final String name = value.trim();
            if (name.isEmpty || name.length > _kNameMaxLength) {
              return '分类名要填 1 ~ $_kNameMaxLength 个字，太长了记账时显示不下。';
            }
            if (controller.nameExists(kind, name,
                excludeId: editing?.id)) {
              return '已经有同名分类「$name」了，换个名字。';
            }
            return null;
          },
        ),

        // ② 图标：内置矢量图标网格 / 上传图片（统一图片层）
        SheetFormCustomItem(
          key: 'icon',
          builder: (BuildContext context, ValueChanged<Object?> onChanged) =>
              _IconField(
            initial: editing?.icon ??
                const CategoryIcon(kind: CategoryIconKind.icon, value: 'other'),
            onChanged: onChanged,
          ),
        ),

        // ③ 排序：填 1~N 的数字，插到目标位置其余顺移
        SheetFormCustomItem(
          key: 'order',
          label: '排序',
          builder: (BuildContext context, ValueChanged<Object?> onChanged) =>
              _OrderField(
            initial: displayOrder,
            max: siblings.length + (editing == null ? 1 : 0),
            onChanged: onChanged,
          ),
        ),

        // ④ 显示开关（隐藏后记账时不会出现，已记过的账不受影响）
        SheetFormToggleItem(
          key: 'visible',
          label: '在记账时显示',
          initialValue: !(editing?.hidden ?? false),
        ),

        // ⑤ 语义标记：支出「必须花的 / 可省的」，收入「每月都有 / 偶尔才有」
        SheetFormCustomItem(
          key: kind == CategoryKind.expense ? 'necessity' : 'stability',
          label: kind == CategoryKind.expense ? '开支性质' : '收入稳定性',
          builder: (BuildContext context, ValueChanged<Object?> onChanged) =>
              _ChoiceField(
            options: kind == CategoryKind.expense
                ? const <AppSegmentOption<String>>[
                    AppSegmentOption<String>(value: 'unset', label: '不标记'),
                    AppSegmentOption<String>(value: 'must', label: '必须花的'),
                    AppSegmentOption<String>(value: 'flex', label: '可省的'),
                  ]
                : const <AppSegmentOption<String>>[
                    AppSegmentOption<String>(value: 'unset', label: '不标记'),
                    AppSegmentOption<String>(value: 'fixed', label: '每月都有'),
                    AppSegmentOption<String>(
                        value: 'occasional', label: '偶尔才有'),
                  ],
            initial: kind == CategoryKind.expense
                ? (editing?.necessity.dbValue ?? 'unset')
                : (editing?.stability.dbValue ?? 'unset'),
            onChanged: onChanged,
          ),
        ),
      ],
    ),
  );
}

/// 分类表单的提交逻辑（本文件唯一一处业务动态逻辑）。
///
/// 工作逻辑：由 [FormSheetContent] 校验通过后回调 → 从 [SheetFormValues]
/// 按 key 取值（用户没动过的字段用编辑对象初值兜底）→ `await controller.save`
/// → 成功才由公共组件关闭弹层；抛异常则公共组件提示且弹窗保持打开。
/// 图片落盘 / 删旧图的两阶段提交在 CategoryController 内部完成。
Future<void> _saveCategory({
  required CategoryController controller,
  required CategoryKind kind,
  required CategoryRecord? category,
  required int fallbackOrder,
  required SheetFormValues values,
}) async {
  final String name = values.text('name').trim();

  // 用户没动过的字段用编辑对象的初值兜底（FormSheetValues 里是 null）。
  final CategoryIconInput icon =
      values.raw('icon') as CategoryIconInput? ?? _initialIconFor(category);
  final int targetIndex = ((values.raw('order') as int?) ?? fallbackOrder) - 1;
  final bool visible = values.flag('visible');
  final String mark = (values.raw(kind == CategoryKind.expense
          ? 'necessity'
          : 'stability') as String?) ??
      'unset';

  await controller.save(
    id: category?.id,
    kind: kind,
    name: name,
    icon: icon,
    targetIndex: targetIndex < 0 ? 0 : targetIndex,
    hidden: !visible,
    necessity: kind == CategoryKind.expense
        ? CategoryNecessity.fromDb(mark)
        : CategoryNecessity.unset,
    stability: kind == CategoryKind.income
        ? CategoryStability.fromDb(mark)
        : CategoryStability.unset,
  );
}

/// 编辑对象没动图标时的兜底值（用户不改图标 → FormSheetValues 里是 null）。
CategoryIconInput _initialIconFor(CategoryRecord? category) {
  final CategoryIcon icon = category?.icon ??
      const CategoryIcon(kind: CategoryIconKind.icon, value: 'other');
  return switch (icon.kind) {
    CategoryIconKind.icon => CategoryIconInput(
        kind: CategoryIconKind.icon,
        iconKey: icon.value,
      ),
    CategoryIconKind.image => CategoryIconInput(
        kind: CategoryIconKind.image,
        imageRef: icon.imageRef,
      ),
    CategoryIconKind.text => CategoryIconInput(
        kind: CategoryIconKind.text,
      ),
  };
}

/// 图标选择：内置矢量图标网格 + 上传图片 / 恢复默认。
///
/// 【局部状态工作逻辑】
///   · `_imageMode` 决定预览区显示「统一单图选择器」还是内置图标徽章；
///   · 点内置图标 → 切回内置模式、清空待上传图片 → 上抛 CategoryIconInput；
///   · 上传新图 → SingleImagePickerWidget 回传 ImageCandidate → 保存候选、
///     上抛；点它右上角的 ❌ 回传 null → 回到内置模式；
///   · 组件只把「意图」上抛，图片落盘/删旧图由 CategoryController 的
///     两阶段提交负责，这里不碰文件系统、不碰数据库。