part of '../az_sheets.dart';

/// 分期·提前还清 的弹层结果：只承载这一形态需要的五个值。
/// 【所属模块】screens/ledger · 还款弹层（分期·提前还清）
/// 【实现功能】把规则算定的实还总额、付款账户、结清规则与该规则专属输入交给详情页；不含违约金、先还本期等贷款字段。
/// 【使用限制】不可变；金额单位元；`amount` 由 `AzSettleFacts.breakdown` 算定，不是用户手填；`ruleRatio` / `serviceFee` 只在对应规则下有值。
/// 【入参与结果】构造收 amount / repayAccountId / settleRule / ruleRatio / serviceFee；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方须判 mounted 与账户为空。
class InstallmentPrepayResult {
  const InstallmentPrepayResult({
    required this.amount,
    required this.repayAccountId,
    required this.settleRule,
    this.ruleRatio,
    this.serviceFee,
  });

  final double amount;
  final int? repayAccountId;
  final String settleRule;
  final double? ruleRatio;
  final double? serviceFee;
}

/// 分期·提前还清：直达 IF-Z18。
///
/// 与另外三个还款弹层是并列关系，不共享形态标记：本文件不含任何形态标记字段。
/// 信用卡 / 消费分期的常规操作只有「提前还清」一种，没有「是否全额结清」开关、
/// 也没有部分提前还的缩期 / 降额模式。本次实还金额不手填，由提前结清规则算定，
/// 并在规则下方给与贷款提前还款同形态的实时构成行。要改这一形态，只看这一个文件。
/// 【所属模块】screens/ledger · 还款弹层（分期·提前还清）
/// 【实现功能】选「提前结清规则」，按规则显隐「比例」或「另收服务费金额」；用实时构成行摆出「本次实还 = 剩余本金 + 本期利息 + 本期手续费 + 剩余手续费 + 额外费用」；取消返回 null。
/// 【使用限制】只收集动作输入与规则专属参数，不自己拼金额公式（`AzSettleFacts.breakdown` 是唯一真源）；规则五值由业务层校验；比例 / 服务费隐藏时连草稿都不写；复用的全是抽象公共组件（AppSheetShell / FormSheetDynamicContent / SheetFormItem / SheetBreakdownRow / AzChoiceField / AzAccountField），不提取业务复用层。
/// 【入参与结果】收 context / 名称 / 次表事实 `AzSettleFacts` / 可选标题 / 主表已绑定账户 id；返回 `Future<InstallmentPrepayResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<InstallmentPrepayResult?> showInstallmentPrepaySheet(
  BuildContext context, {
  required String name,
  required AzSettleFacts facts,
  String? title,
  int defaultAccountId = 0,
}) async {
  // 新增负债时 link_account_id 是可选技术列，用户几乎不会填；若还款时只回落
  // 主表，resolveRepayAccountIn 会抛错、整笔还款 100% 失败。这里直接从账户
  // 账本给出可选账户，信用卡不作为扣款账户（IF-Z23）。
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
      title: title ?? '提前还清',
      subtitle: name,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还清',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetDynamicContent(
      controller: controller,
      // 条件显隐与值收集共用一份判据：不匹配的规则专属输入连草稿都不写，
      // 杜绝切回时带出上次填过的旧比例 / 旧服务费。
      hiddenKeys: (SheetFormValues v) => <String>{
        if (v.text('settleRule').trim() != 'ratio_of_remaining') 'ruleRatio',
        if (v.text('settleRule').trim() != 'extra_service_fee') 'serviceFee',
      },
      dynamicRows: <SheetFormDynamicRow>[
        SheetFormDynamicRow(
          afterKey: 'settleRule',
          builder: (SheetFormValues v) => _settleBreakdown(v, facts: facts),
        ),
      ],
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
        SheetFormSingleLineTextItem(
          key: 'ruleRatio',
          label: '比例（5% 填 0.05）',
          initialValue: '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _settleRatioValidator,
        ),
        SheetFormSingleLineTextItem(
          key: 'serviceFee',
          label: '另收服务费金额',
          initialValue: '',
          hint: '0.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _settleFeeValidator,
        ),
      ],
    ),
  );
  if (values == null || !context.mounted) return null;
  final String settleRule = values.text('settleRule').trim();
  final double? ratio = double.tryParse(values.text('ruleRatio').trim());
  final double? fee = double.tryParse(values.text('serviceFee').trim());
  // 与构成行同一个真源：界面上看到的数就是写库要用的数。
  final AzSettleBreakdown breakdown = facts.breakdown(
    rule: settleRule,
    ratio: ratio,
    serviceFee: fee,
  );
  if (breakdown.total <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  return InstallmentPrepayResult(
    amount: breakdown.total,
    repayAccountId: repayAccountId,
    settleRule: settleRule,
    ruleRatio: settleRule == 'ratio_of_remaining' ? ratio : null,
    serviceFee: settleRule == 'extra_service_fee' ? fee : null,
  );
}

/// 比例只校验格式与下限，不校验「该按哪个基数收」。
String? _settleRatioValidator(String v) {
  final String t = v.trim();
  if (t.isEmpty) return '按剩余本金比例必须填比例';
  final double? d = double.tryParse(t);
  if (d == null || d < 0) return '请填不小于 0 的比例';
  return null;
}

/// 服务费只校验格式与下限，不校验「该不该收」。
String? _settleFeeValidator(String v) {
  final String t = v.trim();
  if (t.isEmpty) return '另收服务费必须填金额';
  final double? d = double.tryParse(t);
  if (d == null || d < 0) return '请填不小于 0 的金额';
  return null;
}

/// 实时构成行：把规则算定的「本次实还」摆成可核对的等式。
/// 与贷款·提前还款弹层的 `_repayBreakdown` 同形态（同一个 `SheetBreakdownRow`），
/// 但参数来自 `AzSettleFacts.breakdown`，不另拼一套相加式。
/// 【所属模块】screens/ledger · 还款弹层（分期·提前还清）
/// 【实现功能】按当前规则与专属输入重算五段并展示合计，给出口径说明。
/// 【使用限制】纯展示；不写值、不判断规则、不调服务；只属于本形态，不带形态参数。
/// 【入参与结果】收当前表单值与次表事实；返回 SheetBreakdownRow。
/// 【异常与调用方处理】解析失败按 0 处理；不抛异常。
Widget _settleBreakdown(
  SheetFormValues v, {
  required AzSettleFacts facts,
}) {
  final String rule = v.text('settleRule').trim();
  final AzSettleBreakdown b = facts.breakdown(
    rule: rule,
    ratio: double.tryParse(v.text('ruleRatio').trim()),
    serviceFee: double.tryParse(v.text('serviceFee').trim()),
  );
  return SheetBreakdownRow(
    totalLabel: '本次实还',
    total: b.total,
    parts: <SheetBreakdownPart>[
      SheetBreakdownPart('剩余本金', b.remainingPrincipal),
      if (b.perTermInterest > 0)
        SheetBreakdownPart('本期利息', b.perTermInterest),
      if (b.perTermFee > 0) SheetBreakdownPart('本期手续费', b.perTermFee),
      if (b.remainingFee > 0) SheetBreakdownPart('剩余手续费', b.remainingFee),
      if (b.extraFee > 0) SheetBreakdownPart('额外费用', b.extraFee),
    ],
    hint: '本次实还按提前结清规则算定，从付款账户只扣这一笔',
  );
}
