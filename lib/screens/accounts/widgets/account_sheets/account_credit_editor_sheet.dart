part of '../account_sheets.dart';

/// showCreditAccountEditorSheet：新增 / 编辑信用卡，一个类别一个弹层。
///
/// 与另外三个账户类别是并列关系，本文件不含 kind 形态参数，也没有
/// `if (kind == ...)` 一类分支；只复用抽象公共组件与同 library 的字段零件。
/// 【所属模块】screens/accounts · 账户编辑弹层（信用卡账户）
/// 【实现功能】收集名称、具体类型、总额度、账单日、还款日、还款账户与备注；还款账户候选只给流动资金账户。
/// 【使用限制】具体类型候选按本类别静态清单给出；不写库；复用的全是抽象公共组件与私有字段零件。
/// 【入参与结果】收 context / 控制器 / 可选已有记录；返回 `Future<void>`，调用方必须判 mounted。
/// 【异常与调用方处理】校验失败由 FormSheetContent 保留弹窗；写库异常由 Controller 上抛。
Future<void> showCreditAccountEditorSheet(
  BuildContext context, {
  required AccountController catalog,
  required CreditCardAccountController credit,
  AccountRecord? account,
}) async {
  final AccountRecord? editing = account;
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editing == null ? '新增信用卡账户' : '编辑账户',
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
      onSubmit: (SheetFormValues values) => _saveCreditAccount(
        credit: credit,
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
            kind: AccountKind.credit,
            initial: editing?.type ?? AccountType.defaultTypeFor(AccountKind.credit),
            onChanged: onChanged,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'limit',
          label: '总额度',
          isRequired: true,
          initialValue: editing?.creditLimit?.toStringAsFixed(0) ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormSingleLineTextItem(
          key: 'statementDay',
          label: '账单日（1 ~ 31）',
          isRequired: true,
          initialValue: '${editing?.statementDay ?? 5}',
          keyboardType: TextInputType.number,
          validator: (String v) => _dayError(v, '账单日'),
        ),
        SheetFormSingleLineTextItem(
          key: 'dueDay',
          label: '还款日（1 ~ 31）',
          isRequired: true,
          initialValue: '${editing?.dueDay ?? 25}',
          keyboardType: TextInputType.number,
          validator: (String v) => _dayError(v, '还款日'),
        ),
        SheetFormCustomItem(
          key: 'repayTo',
          label: '还款账户',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _AccountPickerField(
            accounts: catalog.all
                .where((AccountRecord r) =>
                    r.kind == AccountKind.liquid &&
                    !r.isDeleted &&
                    !r.archived)
                .toList(growable: false),
            initialId: editing?.repayAccountId,
            onChanged: onChanged, hint: '',
          ),
        ),
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// 保存逻辑只属本形态：交给 CreditCardAccountController。
Future<void> _saveCreditAccount({
  required CreditCardAccountController credit,
  required AccountRecord? editing,
  required SheetFormValues values,
}) async {
  AccountType type = values.raw('type') as AccountType? ??
      editing?.type ??
      AccountType.defaultTypeFor(AccountKind.credit);
  if (!type.supports(AccountKind.credit)) {
    type = AccountType.defaultTypeFor(AccountKind.credit);
  }
  final double limit = double.tryParse(values.text('limit').trim()) ??
      editing?.creditLimit ??
      0;
  final int statementDay = int.tryParse(values.text('statementDay').trim()) ??
      editing?.statementDay ??
      5;
  final int dueDay = int.tryParse(values.text('dueDay').trim()) ??
      editing?.dueDay ??
      25;
  final int? repayTo =
      values.raw('repayTo') as int? ?? editing?.repayAccountId;
  await credit.save(
    id: editing?.id,
    type: type,
    name: values.text('name'),
    creditLimit: limit,
    statementDay: statementDay,
    dueDay: dueDay,
    repayAccountId: repayTo,
    // 界面暂不开放该字段，编辑时沿用旧值，避免被默认值悄悄覆盖。
    minPaymentRate: editing?.minPaymentRate ?? 0.1,
    note: values.text('note'),
  );
}
