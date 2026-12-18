part of '../category_editor_sheet.dart';

/// 收入分类编辑弹层：新增 / 编辑收入分类，一个类别一个弹层。
///
/// 与另一个类别是并列关系，本文件不含 kind 形态参数，也没有
/// `kind == CategoryKind.xxx` 一类分支；只复用抽象公共组件与同 library 的字段零件。
/// 【所属模块】screens/category · 分类编辑弹层（收入）
/// 【实现功能】收集名称、图标、排序、显示开关与「收入稳定性」，编辑态带出已有值。
/// 【使用限制】名称 1 ~ 8 字且同类别不重名；不写库；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 控制器 / 可选已有记录；返回 `Future<void>`，调用方必须判 mounted。
/// 【异常与调用方处理】校验失败由 FormSheetContent 保留弹窗；图片落盘与删旧图由 CategoryController 两阶段提交。
Future<void> showIncomeCategoryEditorSheet(
  BuildContext context, {
  required CategoryController controller,
  CategoryRecord? category,
}) async {
  final CategoryRecord? editing = category;

  // 排序号：新增排末尾，编辑取当前位置（1-based）
  final List<CategoryRecord> siblings =
      controller.managed(CategoryKind.income, includeHidden: true);
  final int displayOrder = editing == null
      ? siblings.length + 1
      : siblings.indexWhere((CategoryRecord r) => r.id == editing.id) + 1;

  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editing == null ? '新增收入分类' : '编辑分类',
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _saveIncomeCategory(
        controller: controller,
        category: editing,
        fallbackOrder: displayOrder,
        values: values,
      ),
      items: <SheetFormItem>[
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
            if (controller.nameExists(CategoryKind.income, name,
                excludeId: editing?.id)) {
              return '已经有同名分类「$name」了，换个名字。';
            }
            return null;
          },
        ),
        SheetFormCustomItem(
          key: 'icon',
          builder: (BuildContext context, ValueChanged<Object?> onChanged) =>
              _IconField(
            initial: editing?.icon ??
                const CategoryIcon(kind: CategoryIconKind.icon, value: 'other'),
            onChanged: onChanged,
          ),
        ),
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
        SheetFormToggleItem(
          key: 'visible',
          label: '在记账时显示',
          initialValue: !(editing?.hidden ?? false),
        ),
        SheetFormCustomItem(
          key: 'stability',
          label: '收入稳定性',
          builder: (BuildContext context, ValueChanged<Object?> onChanged) =>
              _ChoiceField(
            options: const <AppSegmentOption<String>>[
                    AppSegmentOption<String>(value: 'unset', label: '不标记'),
                    AppSegmentOption<String>(value: 'fixed', label: '每月都有'),
                    AppSegmentOption<String>(value: 'occasional', label: '偶尔才有'),
                  ],
            initial: (editing?.stability.dbValue ?? 'unset'),
            onChanged: onChanged,
          ),
        ),
      ],
    ),
  );
}

/// 提交逻辑只属本形态：从 SheetFormValues 取值后交给 CategoryController.save。
Future<void> _saveIncomeCategory({
  required CategoryController controller,
  required CategoryRecord? category,
  required int fallbackOrder,
  required SheetFormValues values,
}) async {
  final String name = values.text('name').trim();
  final CategoryIconInput icon =
      values.raw('icon') as CategoryIconInput? ?? _initialIconFor(category);
  final int targetIndex = ((values.raw('order') as int?) ?? fallbackOrder) - 1;
  final bool visible = values.flag('visible');
  final String mark =
      (values.raw('stability') as String?) ?? 'unset';
  await controller.save(
    id: category?.id,
    kind: CategoryKind.income,
    name: name,
    icon: icon,
    targetIndex: targetIndex < 0 ? 0 : targetIndex,
    hidden: !visible,
    necessity: CategoryNecessity.unset,
    stability: CategoryStability.fromDb(mark),
  );
}
