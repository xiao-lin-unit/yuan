part of '../account_sheets.dart';

/// showLiquidAccountEditorSheet：新增 / 编辑流动资金，一个类别一个弹层。
///
/// 与另外三个账户类别是并列关系，本文件不含 kind 形态参数，也没有
/// `if (kind == ...)` 一类分支；只复用抽象公共组件与同 library 的字段零件。
/// 【所属模块】screens/accounts · 账户编辑弹层（流动资金账户）
/// 【实现功能】收集名称、具体类型、开户余额与备注；开户余额只在新建时出现，避免破坏「期初 + Σ流水 = 余额」恒等式。
/// 【使用限制】具体类型候选按本类别静态清单给出；不写库；复用的全是抽象公共组件与私有字段零件。
/// 【入参与结果】收 context / 控制器 / 可选已有记录；返回 `Future<void>`，调用方必须判 mounted。
/// 【异常与调用方处理】校验失败由 FormSheetContent 保留弹窗；写库异常由 Controller 上抛。
Future<void> showLiquidAccountEditorSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  AccountRecord? account,
}) async {
  final AccountRecord? editing = account;
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editing == null ? '新增流动资金账户' : '编辑账户',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _saveLiquidAccount(
        savings: savings,
        editing: editing,
        values: values,
      ),
      items: <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: 'name',
          label: '账户名称',
          isRequired: true,
          initialValue: editing?.name ?? '',
          maxLength: _kNameMaxLength,
          showClearButton: true,
          validator: (String value) {
            final String name = value.trim();
            if (name.isEmpty || name.length > _kNameMaxLength) {
              return '名称长度需为 1 ~ $_kNameMaxLength 个字符';
            }
            if (catalog.nameExists(name, excludeId: editing?.id)) {
              return '账户「$name」已存在';
            }
            return null;
          },
        ),
        SheetFormCustomItem(
          key: 'type',
          label: '具体类型',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _TypeField(
            kind: AccountKind.liquid,
            initial: editing?.type ?? AccountType.defaultTypeFor(AccountKind.liquid),
            onChanged: onChanged,
          ),
        ),
        if (editing == null) ...<SheetFormItem>[
            SheetFormSingleLineTextItem(
              key: 'initial',
              label: '余额',
              initialValue: '0',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (String value) =>
                  (double.tryParse(value.trim()) ?? -1) < 0
                      ? '金额不得为负数'
                      : null,
            ),
        ],
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// 保存逻辑只属本形态：页面不碰资金方向，交给 SavingsAccountController。
Future<void> _saveLiquidAccount({
  required SavingsAccountController savings,
  required AccountRecord? editing,
  required SheetFormValues values,
}) async {
  AccountType type = values.raw('type') as AccountType? ??
      editing?.type ??
      AccountType.defaultTypeFor(AccountKind.liquid);
  if (!type.supports(AccountKind.liquid)) {
    type = AccountType.defaultTypeFor(AccountKind.liquid);
  }
  final double initial =
      double.tryParse(values.text('initial').trim()) ??
          editing?.initialBalance ??
          0;
  final double? openingTransferIn = null;
  await savings.save(
    id: editing?.id,
    kind: AccountKind.liquid,
    type: type,
    name: values.text('name'),
    initialBalance: initial,
    openingTransferIn: openingTransferIn,
    note: values.text('note'),
    includeInNetWorth: editing?.includeInNetWorth ?? true,
    bindingIds: const <int>{},
  );
}
