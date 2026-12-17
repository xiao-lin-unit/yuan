part of '../az_sheets.dart';
/// 还款动作弹层：还本期与提前还款两种形态，由入口的 prepayMode 决定。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】带出当期应还额作默认金额；还本期只问付款账户与实还金额，提前还款才展开「先还本期 / 违约金 / 结清规则」等动作输入；金额下方给一条随输入实时重算的构成行，取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该不该收违约金；违约金金额由用户按合同填、已含在本次实还中；结清规则五值由业务层校验；不再由弹层里的开关决定走哪个服务入口。
/// 【入参与结果】收 context / 名称 / 是否分期 / 建议金额 / prepayMode / 违约金参考费率 / 可选标题 / 主表已绑定账户 id；返回 `Future<AzRepaySheetResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方须提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<AzRepaySheetResult?> showAzRepaySheet(
  BuildContext context, {
  required String name,
  required bool isInstallment,
  required double suggestedAmount,
  required bool prepayMode,
  double penaltyRate = 0,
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
  final FormSheetDynamicController controller = FormSheetDynamicController();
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
    child: FormSheetDynamicContent(
      controller: controller,
      // 条件显隐与值收集共用一份判据：关掉「是否有违约金」时，违约金金额
      // 这项连草稿都不写，杜绝切回时带出上次填过的旧值。
      hiddenKeys: (SheetFormValues v) => <String>{
        if (!v.flag('hasPenalty')) 'penaltyAmount',
      },
      // 金额下方紧跟一条实时构成行：把「实还 = 本期 + 还本金 + 违约金」
      // 摆成可核对的数字，代替「注意违约金已包含」这类需要用户自己翻译的警告。
      dynamicRow: SheetFormDynamicRow(
        afterKey: 'amount',
        builder: (SheetFormValues v) => _repayBreakdown(
          v,
          suggestedAmount: suggestedAmount,
          prepayMode: prepayMode,
          isInstallment: isInstallment,
          penaltyRate: penaltyRate,
        ),
      ),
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
              label: '先还本期',
              initialValue: true,
              dividerAbove: true,
            ),
            const SheetFormToggleItem(
              key: 'hasPenalty',
              label: '是否有违约金',
              initialValue: false,
              dividerAbove: true,
              infoMessage: '房贷满三年免收、按年限分档、按贷款总额还是按未还本金计算，'
                  '各家合同都不一样。金额由你按合同填进下面的输入框，软件不替银行判断；'
                  '这笔违约金已含在「本次实还金额」里，不会另外从账户扣一次。',
            ),
            SheetFormSingleLineTextItem(
              key: 'penaltyAmount',
              label: '违约金（已含在本次实还中）',
              initialValue: '',
              hint: '按合同填写，0.00',
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              showClearButton: true,
              validator: _penaltyValidator,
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
              keyboardType: TextInputType.numberWithOptions(decimal: true),
            ),
            const SheetFormSingleLineTextItem(
              key: 'serviceFee',
              label: '另收服务费金额',
              initialValue: '',
              keyboardType: TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ],
      ],
    ),
  );
  if (values == null || !context.mounted) return null;
  final double amount = double.tryParse(values.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  final bool hasPenalty = values.flag('hasPenalty');
  final double? penaltyOverride = hasPenalty
      ? double.tryParse(values.text('penaltyAmount').trim())
      : null;
  final AzRepaySheetResult result = AzRepaySheetResult(
    amount: amount,
    repayAccountId: repayAccountId,
    prepay: prepayMode,
    payCurrentTerm: values.flag('payCurrent'),
    hasPenalty: hasPenalty,
    penaltyOverride: penaltyOverride,
    settleAll: values.flag('settleAll'),
    partialMode: 'B',
    settleRule: values.text('settleRule').trim().isEmpty
        ? null
        : values.text('settleRule').trim(),
    ruleRatio: double.tryParse(values.text('ruleRatio').trim()),
    serviceFee: double.tryParse(values.text('serviceFee').trim()),
  );
  // 软校验：本期 + 违约金已超出实还，说明用户很可能把违约金当成另外一笔输入。
  // 只提示一次并由用户决定，确认后照常放行 —— 这种填法不污染金额、不破坏
  // 恒等式，硬拦反而让用户记不了账（软件容纳事实、不审判事实）。
  final double currentTotal = (prepayMode &&
          !isInstallment &&
          result.payCurrentTerm)
      ? suggestedAmount
      : 0;
  final double penalty = penaltyOverride ?? 0;
  if (penalty > 0 && amount < currentTotal + penalty - 0.005) {
    final double gap = currentTotal + penalty - amount;
    bool confirmed = false;
    await AppSheetShell.show<void>(
      context,
      barrierDismissible: false,
      header: SheetHeader(
        title: '核对本次实还',
        centered: true,
        leading: const SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '本次实还里可能没算上违约金',
        description: '本期应还 ${currentTotal.toStringAsFixed(2)} 元 + '
            '违约金 ${penalty.toStringAsFixed(2)} 元，已比本次实还 '
            '${amount.toStringAsFixed(2)} 元多出 ${gap.toStringAsFixed(2)} 元。'
            '违约金是占用本次实还金额的，不会另外从账户扣款；'
            '按当前填法，本次没有金额用于提前还本金，剩余本金不会下降，'
            '也不会因这笔钱变多，差额全部计入这笔贷款的总亏损。',
        secondaryLabel: '返回修改',
        primaryLabel: '确认按此记录',
        icon: AppIcons.warning,
        intent: SheetIntent.warning,
        onPrimaryAsync: () async {
          confirmed = true;
        },
      ),
    );
    if (!confirmed) return null;
  }
  return result;
}

/// 违约金金额只校验格式与下限，不校验「该不该收」「按什么基数算」。
String? _penaltyValidator(String v) {
  final String t = v.trim();
  if (t.isEmpty) return null; // 留空 = 由服务按费率带出默认值
  final double? d = double.tryParse(t);
  if (d == null || d < 0) return '请填不小于 0 的金额';
  return null;
}

/// 实时构成行：把「本次实还 = 本期 + 还本金 + 违约金」摆成可核对的等式。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】按当前表单值算本期、还本金、违约金三段，给出口径说明、费率参考与差额警示。
/// 【使用限制】纯展示；不写值、不判断规则、不调服务；参考费率只作提示、不是唯一真源。
/// 【入参与结果】收当前表单值与建议金额 / 形态 / 参考费率；返回 SheetBreakdownRow。
/// 【异常与调用方处理】解析失败按 0 处理；不抛异常。
Widget _repayBreakdown(
  SheetFormValues v, {
  required double suggestedAmount,
  required bool prepayMode,
  required bool isInstallment,
  required double penaltyRate,
}) {
  final double amount = double.tryParse(v.text('amount').trim()) ?? 0;
  final bool withPenalty = prepayMode && !isInstallment && v.flag('hasPenalty');
  final double current = (prepayMode && !isInstallment && v.flag('payCurrent'))
      ? suggestedAmount
      : 0;
  final double penalty = withPenalty
      ? (double.tryParse(v.text('penaltyAmount').trim()) ?? 0)
      : 0;
  final double principal = amount - current - penalty;
  final double gap = current + penalty - amount;
  // 还本金是推导量，可能为负：等式「实还 = 本期 + 违约金 + 还本金」
  // 任意时点恒成立，负数本身就是最直观的「这么填不对」，不夹成 0 造假等式。
  final List<SheetBreakdownPart> parts = <SheetBreakdownPart>[
    if (current > 0) SheetBreakdownPart('本期', current),
    if (penalty > 0) SheetBreakdownPart('违约金', penalty),
    SheetBreakdownPart('还本金', principal),
  ];
  final String reference = (withPenalty && penaltyRate > 0 && principal > 0)
      ? '按当前还本金 × 费率参考 ${(principal * penaltyRate).toStringAsFixed(2)} 元；'
          '金额以合同为准'
      : '';
  return SheetBreakdownRow(
    totalLabel: '本次实还',
    total: amount,
    parts: parts,
    hint: reference.isEmpty
        ? '本次实还 = 本期应还 + 本次还本金 + 违约金，三项都从这一笔里扣'
        : '违约金已含在本次实还中，不另外扣款；$reference',
    warning: gap > 0.005
        ? '本期与违约金合计已超出本次实还 ${gap.toStringAsFixed(2)} 元，请核对'
        : null,
  );
}
