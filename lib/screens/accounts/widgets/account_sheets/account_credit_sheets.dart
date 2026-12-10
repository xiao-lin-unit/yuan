part of '../account_sheets.dart';
Future<void> showAccountCreditSpendSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '消费出账',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => credit.spend(
        accountId: account.id!,
        amount: double.tryParse(values.text('amount').trim()) ?? 0,
        note: values.text('note'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'available',
          text: '当前已用 ${MoneyFormat.yuan(account.balance)} · '
              '可用 ${MoneyFormat.orDash(account.availableCredit)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '消费金额',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// ① 储蓄类余额调整（3.8：必须填原因、留痕）。
Future<void> showAccountAdjustSheet(
  BuildContext context, {
  required SavingsAccountController savings,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: account.kind == AccountKind.investment
          ? '可用金额调整'
          : '余额调整',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认调整',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => savings.adjustBalance(
        accountId: account.id!,
        actualBalance:
            double.tryParse(values.text('actual').trim()) ?? account.balance,
        reason: values.text('reason'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'current',
          text: account.kind == AccountKind.investment
              ? '当前可用金额：${MoneyFormat.yuan(account.balance)}'
              : '当前余额：${MoneyFormat.yuan(account.balance)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'actual',
          label: '实际余额',
          isRequired: true,
          initialValue: account.balance.toStringAsFixed(0),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              double.tryParse(v.trim()) == null ? _kNumberError : null,
        ),
        SheetFormMultiLineTextItem(
          key: 'reason',
          label: '调整原因',
          isRequired: true,
          minLines: 2,
          maxLines: 2,
          showCounter: false,
          validator: (String v) =>
              v.trim().isEmpty ? '请填写调整原因，便于后续核对' : null,
        ),
      ],
    ),
  );
}

/// ① 信用卡「已用额度校准」：**独立表单**，与储蓄类余额调整分开。
/// 差额 > 0 记出账、差额 < 0 记入账，方向判断与储蓄类相反。
Future<void> showAccountCreditAdjustSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '已用额度校准',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认校准',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => credit.adjustUsedAmount(
        accountId: account.id!,
        actualUsed:
            double.tryParse(values.text('actual').trim()) ?? account.balance,
        reason: values.text('reason'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'current',
          text: '当前已用额度：${MoneyFormat.yuan(account.balance)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'actual',
          label: '实际已用额度',
          isRequired: true,
          initialValue: account.balance.toStringAsFixed(0),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              double.tryParse(v.trim()) == null ? _kNumberError : null,
        ),
        SheetFormMultiLineTextItem(
          key: 'reason',
          label: '校准原因',
          isRequired: true,
          minLines: 2,
          maxLines: 2,
          showCounter: false,
          validator: (String v) =>
              v.trim().isEmpty ? '请填写校准原因，便于后续核对' : null,
        ),
      ],
    ),
  );
}

/// ① 调整信用卡额度（只改属性，不写流水）。
Future<void> showAccountCreditLimitSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '调整额度',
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
      onSubmit: (SheetFormValues values) => credit.setCreditLimit(
        account.id!,
        double.tryParse(values.text('limit').trim()) ?? 0,
      ),
      items: <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: 'limit',
          label: '信用额度',
          isRequired: true,
          initialValue: account.creditLimit?.toStringAsFixed(0) ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormNoteItem(
          key: 'used',
          text: '当前已用 ${MoneyFormat.yuan0(account.balance)}',
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 修改其他资金账户的绑定用途（3.5）。
///
/// 【社保三道锁的第 ① 道在详情页（不显示入口）】这里是防御：万一有人
/// 误调用，也不弹一个「保存后会被 Controller 拒绝」的无效表单。