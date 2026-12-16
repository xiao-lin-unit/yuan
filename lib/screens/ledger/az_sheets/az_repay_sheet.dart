part of '../az_sheets.dart';
/// 还款动作弹层：还本期与提前还款两种形态，由入口的 prepayMode 决定。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】带出当期应还额作默认金额；还本期只问付款账户与实还金额，提前还款才展开「先还本期 / 违约金 / 结清规则」等动作输入；取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该不该收违约金；结清规则五值由业务层校验；不再由弹层里的开关决定走哪个服务入口。
/// 【入参与结果】收 context / 名称 / 是否分期 / 建议金额 / prepayMode / 可选标题 / 主表已绑定账户 id；返回 `Future<AzRepaySheetResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方须提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<AzRepaySheetResult?> showAzRepaySheet(
  BuildContext context, {
  required String name,
  required bool isInstallment,
  required double suggestedAmount,
  required bool prepayMode,
  String? title,
  int defaultAccountId = 0,
}) async {
  // 两个入口两张表：还本期只问「从哪张卡、还多少」，不出现提前还款 /
  // 违约金 / 结清规则等与本期无关的选择；提前还款才展开完整动作输入。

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
      title: title ?? (prepayMode ? '提前还款' : '还本期'),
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
        if (prepayMode) ...<SheetFormItem>[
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
    prepay: prepayMode,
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
