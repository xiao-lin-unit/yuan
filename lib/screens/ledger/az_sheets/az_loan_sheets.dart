part of '../az_sheets.dart';
Future<AzLoanRepayDraft?> showAzLoanRepaySheet(
  BuildContext context, {
  required double remainingPrincipal,
  required double pendingInterest,
}) async {
  final DateTime now = DateTime.now();
  final int todayMs = DateTime(now.year, now.month, now.day)
      .millisecondsSinceEpoch;
  final List<AzChoiceOption> methods = <AzChoiceOption>[
    const AzChoiceOption('principal', '还本金（只冲本金）'),
    const AzChoiceOption('principalInterest', '还本息（先结利息）'),
  ];
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '登记收回',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetContent(
      controller: controller,
      items: <SheetFormItem>[
        SheetFormCustomItem(
          key: 'method',
          label: '收回方式',
          initialValue: 'principal',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzChoiceField(
            options: methods,
            initial: 'principal',
            onChanged: onChanged,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '本次收回金额（待还本金 '
              '${MoneyFormat.yuan0(remainingPrincipal)}'
              ' · 待收利息 ${MoneyFormat.yuan0(pendingInterest)}）',
          isRequired: true,
          hint: '0.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormCustomItem(
          key: 'repaidAt',
          label: '收回日期',
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        const SheetFormMultiLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        final double? a = double.tryParse(values.text('amount').trim());
        if (a == null || a <= 0) {
          throw ArgumentError('请填写大于 0 的收回金额');
        }
      },
    ),
  );
  if (v == null) return null;
  final double amount = double.tryParse(v.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAt = v.raw('repaidAt');
  final int atMs = rawAt is int ? rawAt : todayMs;
  return AzLoanRepayDraft(
    amount: amount,
    method: v.text('method') == 'principalInterest'
        ? AzLoanRepayMethod.principalInterest
        : AzLoanRepayMethod.principal,
    repaidAt: DateTime.fromMillisecondsSinceEpoch(atMs),
    note: v.text('note').trim(),
  );
}

/// 坏账标记由用户主动切换；软件只切收益公式，不擅自把这笔移出总账。
/// 【所属模块】screens/ledger · A3 收回弹层
/// 【实现功能】二次确认「标记可能收不回 / 取消坏账标记」，确认后调服务。
/// 【使用限制】不写库；取消返回即什么都不做。
/// 【入参与结果】收 context / 名称 / 当前是否坏账 / 确认回调；返回 `Future<void>`。
/// 【异常与调用方处理】服务异常上抛，由调用方 try/catch 提示。
Future<void> showAzLoanBadDebtSheet(
  BuildContext context, {
  required String name,
  required bool bad,
  required Future<void> Function() onConfirm,
}) async {
  await AppSheetShell.show<void>(
    context,
    header: const SheetHeader(
      title: '坏账标记',
      centered: true,
      leading: SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title: bad ? '取消「$name」的坏账标记？' : '把「$name」标为可能收不回？',
      description: bad
          ? '总收益恢复为累计已收利息。'
          : '总收益改按「确认收回 − 借出金额」计算，可为负。',
      secondaryLabel: '取消',
      primaryLabel: '确认',
      icon: AppIcons.warning,
      onPrimaryAsync: () async {
        await onConfirm();
      },
    ),
  );
}

/// 一次基金「再次买入」的用户输入；份额与成本净值由服务算，不在这里问。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】承载买入净值、买入金额、费率与是否扣款，交给 AzFundTradeService 算份额。
/// 【使用限制】不可变；feeRate 已是小数（5% → 0.05）；不写库。
/// 【入参与结果】构造收 nav / amount / feeRate / debit / accountId；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。