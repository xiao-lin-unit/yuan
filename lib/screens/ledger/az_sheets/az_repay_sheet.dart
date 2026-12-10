part of '../az_sheets.dart';
Future<AzRepaySheetResult?> showAzRepaySheet(
  BuildContext context, {
  required String name,
  required bool isInstallment,
  required double suggestedAmount,
  int defaultAccountId = 0,
}) async {
  // 新增负债时 link_account_id 是可选技术列，用户几乎不会填；若还款时只回落
  // 主表，resolveRepayAccountIn 会抛错、整笔还款 100% 失败。这里直接从账户
  // 账本给出可选账户，信用卡不作为贷款扣款账户（IF-Z23）。
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null && !a.archived && a.kind != AccountKind.credit)
      .toList(growable: false);
  final List<AzChoiceOption> settleOptions = <AzChoiceOption>[
    for (final String c in _kSettleRules)
      AzChoiceOption(c, _kEnumLabels[c] ?? c),
  ];
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? values = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '还一笔',
      subtitle: name,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还款',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetContent(
      controller: controller,
      items: <SheetFormItem>[
        SheetFormCustomItem(
          key: 'repayAccountId',
          label: '付款账户',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId,
            onChanged: onChanged,
            allowEmpty: false,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '本次实还金额',
          isRequired: true,
          initialValue: suggestedAmount.toStringAsFixed(2),
          hint: '0.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          showClearButton: true,
          validator: (String v) {
            final double? d = double.tryParse(v.trim());
            if (d == null || d <= 0) return '请填大于 0 的金额';
            return null;
          },
        ),
        const SheetFormToggleItem(
          key: 'prepay',
          label: '这是主动提前还款 / 提前结清',
          initialValue: false,
          dividerAbove: true,
        ),
        if (!isInstallment) ...<SheetFormItem>[
          const SheetFormToggleItem(
            key: 'payCurrent',
            label: '先还完本期本金 + 利息 + 费用',
            initialValue: true,
            dividerAbove: true,
          ),
          const SheetFormToggleItem(
            key: 'hasPenalty',
            label: '本次有提前还款违约金',
            initialValue: false,
            dividerAbove: true,
          ),
        ],
        if (isInstallment) ...<SheetFormItem>[
          const SheetFormToggleItem(
            key: 'settleAll',
            label: '全额提前结清',
            initialValue: false,
            dividerAbove: true,
          ),
          SheetFormCustomItem(
            key: 'settleRule',
            label: '提前结清规则',
            initialValue: _kSettleRules.first,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzChoiceField(
              options: settleOptions,
              initial: _kSettleRules.first,
              onChanged: onChanged,
            ),
          ),
          const SheetFormSingleLineTextItem(
            key: 'ruleRatio',
            label: '比例（5% 填 0.05）',
            initialValue: '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SheetFormSingleLineTextItem(
            key: 'serviceFee',
            label: '另收服务费金额',
            initialValue: '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ],
    ),
  );
  if (values == null) return null;
  final double amount = double.tryParse(values.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  return AzRepaySheetResult(
    amount: amount,
    repayAccountId: repayAccountId,
    prepay: values.flag('prepay'),
    payCurrentTerm: values.flag('payCurrent'),
    hasPenalty: values.flag('hasPenalty'),
    settleAll: values.flag('settleAll'),
    partialMode: 'B',
    settleRule: values.text('settleRule').trim().isEmpty
        ? null
        : values.text('settleRule').trim(),
    ruleRatio: double.tryParse(values.text('ruleRatio').trim()),
    serviceFee: double.tryParse(values.text('serviceFee').trim()),
  );
}
