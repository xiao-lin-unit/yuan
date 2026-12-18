part of '../account_sheets.dart';

/// showInvestmentAccountEditorSheet：新增 / 编辑投资，一个类别一个弹层。
///
/// 与另外三个账户类别是并列关系，本文件不含 kind 形态参数，也没有
/// `if (kind == ...)` 一类分支；只复用抽象公共组件与同 library 的字段零件。
/// 【所属模块】screens/accounts · 账户编辑弹层（投资账户）
/// 【实现功能】收集名称、具体类型、可用金额、转入金额与备注；可用金额与转入金额只在新建时出现，留空时净转入额由 Controller 用可用金额兜底。
/// 【使用限制】具体类型候选按本类别静态清单给出；不写库；复用的全是抽象公共组件与私有字段零件。
/// 【入参与结果】收 context / 控制器 / 可选已有记录；返回 `Future<void>`，调用方必须判 mounted。
/// 【异常与调用方处理】校验失败由 FormSheetContent 保留弹窗；写库异常由 Controller 上抛。
Future<void> showInvestmentAccountEditorSheet(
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
      title: editing == null ? '新增投资账户' : '编辑账户',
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
      onSubmit: (SheetFormValues values) => _saveInvestmentAccount(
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
            kind: AccountKind.investment,
            initial: editing?.type ?? AccountType.defaultTypeFor(AccountKind.investment),
            onChanged: onChanged,
          ),
        ),
        if (editing == null) ...<SheetFormItem>[
            SheetFormSingleLineTextItem(
              key: 'initial',
              label: '可用金额',
              initialValue: '0',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (String value) =>
                  (double.tryParse(value.trim()) ?? -1) < 0
                      ? '金额不得为负数'
                      : null,
            ),
            SheetFormSingleLineTextItem(
              key: 'transferIn',
              label: '转入金额',
              initialValue: '',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              validator: (String value) {
                final String t = value.trim();
                if (t.isEmpty) return null;
                final double? v = double.tryParse(t);
                return (v == null || v < 0) ? '转入金额不得为负数' : null;
              },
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
Future<void> _saveInvestmentAccount({
  required SavingsAccountController savings,
  required AccountRecord? editing,
  required SheetFormValues values,
}) async {
  AccountType type = values.raw('type') as AccountType? ??
      editing?.type ??
      AccountType.defaultTypeFor(AccountKind.investment);
  if (!type.supports(AccountKind.investment)) {
    type = AccountType.defaultTypeFor(AccountKind.investment);
  }
  final double initial =
      double.tryParse(values.text('initial').trim()) ??
          editing?.initialBalance ??
          0;
  final String transferInText = values.text('transferIn').trim();
  final double? openingTransferIn =
      editing == null
          ? (transferInText.isEmpty ? null : double.tryParse(transferInText))
          : null;
  await savings.save(
    id: editing?.id,
    kind: AccountKind.investment,
    type: type,
    name: values.text('name'),
    initialBalance: initial,
    openingTransferIn: openingTransferIn,
    note: values.text('note'),
    includeInNetWorth: editing?.includeInNetWorth ?? true,
    bindingIds: const <int>{},
  );
}
