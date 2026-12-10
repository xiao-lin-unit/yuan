part of '../account_sheets.dart';
Future<void> showAccountTransferSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  required AccountRecord account,
  required AccountTransferDirection direction,
}) async {
  final AccountKindPolicy policy = AccountKindPolicies.of(account.kind);
  if (!policy.supportsTransfer) {
    throw StateError('信用卡账户不参与账户转账，还款请使用还款功能');
  }
  final bool isOutwards =
      direction == AccountTransferDirection.outwards;
  final String actionLabel =
      isOutwards ? policy.transferOutLabel : policy.transferInLabel;
  final Set<AccountKind> allowed =
      isOutwards ? policy.outgoingTargets : policy.incomingSources;
  // 对手账户只列策略允许的类别；自己、已软删 / 已归档一律排除。
  final List<AccountRecord> candidates = catalog.all
      .where(
        (AccountRecord r) =>
            !r.isDeleted &&
            !r.archived &&
            r.id != account.id &&
            allowed.contains(r.kind),
      )
      .toList(growable: false);
  final formController = FormSheetController();

  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: actionLabel,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认$actionLabel',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _transfer(
        savings: savings,
        values: values,
        account: account,
        direction: direction,
      ),
      items: <SheetFormItem>[
        // 固定端：只读展示 + initialValue 写入表单值，不提供下拉，不可修改。
        SheetFormCustomItem(
          key: isOutwards ? 'from' : 'to',
          label: isOutwards ? '转出账户' : '转入账户',
          initialValue: account.id,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _FixedAccountField(account: account),
        ),
        // 活动端：只列策略允许的类别。
        SheetFormCustomItem(
          key: isOutwards ? 'to' : 'from',
          label: isOutwards ? '转入账户' : '转出账户',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _AccountPickerField(
            accounts: candidates,
            hint: '请选择${isOutwards ? '转入' : '转出'}账户',
            onChanged: onChanged,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: isOutwards ? '$actionLabel金额' : '转入金额',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// ① 信用卡「立即还款」：**独立表单，独立处理器**。
///
/// 不再是「预置转入账户的转账」：还款会同时减少来源储蓄账户余额与
/// 信用卡已用额度，两条流水用各自类别的规则，且金额不得超过已用额度。
Future<void> showAccountRepaySheet(
  BuildContext context, {
  required AccountController catalog,
  required CreditCardAccountController credit,
  required AccountRecord creditCard,
}) async {
  final formController = FormSheetController();
  final List<AccountRecord> sources = catalog.all
      .where((AccountRecord r) =>
          r.kind == AccountKind.liquid && !r.isDeleted && !r.archived)
      .toList(growable: false);
  final double used = creditCard.balance;
  // 本期应还（G9 / 契-13）：打开时现算的展示值，不落表、不预生成计划行。
  // 取数失败不让弹层打不开，退化成「按当前累计欠款」的旧行为。
  CreditStatementDue? due;
  try {
    due = await credit.statementDue(creditCard.id!);
  } on Object {
    due = null;
  }
  final double suggestedAmount = due == null
      ? used
      : (due.remaining > 0 && due.remaining < used ? due.remaining : used);

  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '${creditCard.name} 还款',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还款',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _repay(
        credit: credit,
        creditCard: creditCard,
        values: values,
      ),
      items: <SheetFormItem>[
        // if (due != null)
        //   SheetFormNoteItem(
        //     key: 'statementDue',
        //     text: '本期应还 ${MoneyFormat.yuan(due.billed)} · '
        //         '账单周期 ${due.period.label} · '
        //         '出账后已还 ${MoneyFormat.yuan(due.paidSinceStatement)} · '
        //         '剩余待还 ${MoneyFormat.yuan(due.remaining)}。'
        //         '按本地流水现算，以银行账单为准。',
        //     align: TextAlign.start,
        //   ),
        SheetFormNoteItem(
          key: 'cardInfo',
          text: '当前已用 ${MoneyFormat.yuan(used)} · '
              '账单日每月 ${creditCard.statementDay ?? "—"} 日 · '
              '还款日每月 ${creditCard.dueDay ?? "—"} 日'
              // '最低还款约 ${MoneyFormat.yuan0(used * creditCard.minPaymentRate)}'
          ,
          align: TextAlign.start,
        ),
        SheetFormCustomItem(
          key: 'from',
          label: '还款来源',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _AccountPickerField(
            accounts: sources,
            initialId: creditCard.repayAccountId,
            hint: '请选择流动资金账户',
            onChanged: onChanged,
          ),
        ),
        // 本息合计：允许大于当前已用额度（差额就是利息），所以这里
        // 不再拿 used 做上限；真正的交叉校验在 _repay / Controller.repay
        // （validator 只能看到自己这一项，拿不到利息字段的值）。
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '还款金额',
          isRequired: true,
          initialValue: suggestedAmount > 0
              ? suggestedAmount.toStringAsFixed(2)
              : '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormSingleLineTextItem(
          key: 'interest',
          label: '其中利息',
          initialValue: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) {
            final double? n = double.tryParse(v.trim());
            if (n == null) return _kNumberError;
            if (n < 0) return '利息不得为负数';
            return null;
          },
        ),
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// ① 信用卡消费出账：direction = out，credit 规则下已用额度增加。
Future<void> _transfer({
  required SavingsAccountController savings,
  required SheetFormValues values,
  required AccountRecord account,
  required AccountTransferDirection direction,
}) async {
  final int? from = values.raw('from') as int?;
  final int? to = values.raw('to') as int?;
  final bool isOutwards =
      direction == AccountTransferDirection.outwards;
  if (from == null || to == null) {
    throw StateError('请选择${isOutwards ? '转入' : '转出'}账户');
  }
  // 固定端不可修改：即使有人手改了表单值，也在这里挡回去。
  final int? fixed = isOutwards ? from : to;
  if (fixed != account.id) {
    throw StateError('当前账户固定为${isOutwards ? '转出' : '转入'}方，不可修改');
  }
  // 同一个接口：类别校验由 SavingsAccountController 内的策略完成。
  await savings.transfer(
    fromId: from,
    toId: to,
    amount: double.tryParse(values.text('amount').trim()) ?? 0,
    note: values.text('note'),
  );
}

Future<void> _repay({
  required CreditCardAccountController credit,
  required AccountRecord creditCard,
  required SheetFormValues values,
}) async {
  final int? from = values.raw('from') as int? ??
      creditCard.repayAccountId;
  if (from == null) throw StateError('请选择还款来源账户');
  final double amount =
      double.tryParse(values.text('amount').trim()) ?? 0;
  final double interest =
      double.tryParse(values.text('interest').trim()) ?? 0;
  // 交叉校验在这里做：validator 只能看到单个字段，拿不到「还款金额」。
  // 抛出的信息会由 FormSheetContent 的 SnackBar 显示，弹层保持打开，
  // 所以写成完整可读的一句话，不写内部字段名。
  if (interest >= amount) {
    throw ArgumentError('利息需小于还款金额，本金要大于 0');
  }
  if (amount - interest > creditCard.balance + 0.000001) {
    throw ArgumentError('本金不能超过当前已用额度');
  }
  await credit.repay(
    creditCardId: creditCard.id!,
    fromAccountId: from,
    amount: amount,
    interest: interest,
    note: values.text('note'),
  );
}
