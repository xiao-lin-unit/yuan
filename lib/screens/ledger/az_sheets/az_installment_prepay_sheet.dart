part of '../az_sheets.dart';

/// 分期·提前还款 的弹层结果：只承载这一形态需要的六个值。
/// 【所属模块】screens/ledger · 还款弹层（分期·提前还款）
/// 【实现功能】把实还额、付款账户与「全额提前结清」五规则所需的输入交给详情页；不含违约金等贷款字段。
/// 【使用限制】不可变；金额单位元；settleRule 五值由业务层校验；partialMode 由调用方按本形态固定为 B。
/// 【入参与结果】构造收 amount / repayAccountId / settleAll / settleRule / ruleRatio / serviceFee；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方须判 mounted 与账户为空。
class InstallmentPrepayResult {
  const InstallmentPrepayResult({
    required this.amount,
    required this.repayAccountId,
    required this.settleAll,
    this.settleRule,
    this.ruleRatio,
    this.serviceFee,
  });

  final double amount;
  final int? repayAccountId;
  final bool settleAll;
  final String? settleRule;
  final double? ruleRatio;
  final double? serviceFee;
}

/// 分期·提前还款 / 全额提前结清：直达 IF-Z18。
///
/// 与另外三个还款弹层是并列关系，不共享形态标记：本文件不存在
/// 不含任何形态标记字段，也没有实时构成行与违约金参考值
/// （分期结清的实还额由服务按 settle_rule 算定覆盖，不是
/// 「本期 + 还本金 + 违约金」这个等式）。要改这一形态，只看这一个文件。
/// 【所属模块】screens/ledger · 还款弹层（分期·提前还款）
/// 【实现功能】带出当期应还额作默认金额；展开「全额提前结清 / 提前结清规则 / 比例 / 另收服务费金额」动作输入；取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该用哪条结清规则；规则五值由业务层校验；复用的全是抽象公共组件（AppSheetShell / FormSheetContent / SheetFormItem / AzChoiceField / AzAccountField），不提取业务复用层。
/// 【入参与结果】收 context / 名称 / 建议金额 / 可选标题 / 主表已绑定账户 id；返回 `Future<InstallmentPrepayResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<InstallmentPrepayResult?> showInstallmentPrepaySheet(
  BuildContext context, {
  required String name,
  required double suggestedAmount,
  String? title,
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
      title: title ?? '提前还款',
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
    ),
  );
  if (values == null || !context.mounted) return null;
  final double amount = double.tryParse(values.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  final String settleRule = values.text('settleRule').trim();
  return InstallmentPrepayResult(
    amount: amount,
    repayAccountId: repayAccountId,
    settleAll: values.flag('settleAll'),
    settleRule: settleRule.isEmpty ? null : settleRule,
    ruleRatio: double.tryParse(values.text('ruleRatio').trim()),
    serviceFee: double.tryParse(values.text('serviceFee').trim()),
  );
}
