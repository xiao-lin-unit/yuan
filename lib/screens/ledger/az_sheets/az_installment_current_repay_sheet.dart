part of '../az_sheets.dart';

/// 分期·还本期 的弹层结果：只承载这一形态需要的两个值。
/// 【所属模块】screens/ledger · 还款弹层（分期·还本期）
/// 【实现功能】把「从哪张卡扣、这一期实还多少」交给详情页；不含违约金、结清规则等别形态的字段。
/// 【使用限制】不可变；金额单位元；repayAccountId 为空表示还没有可用账户，调用方须提示先建账户。
/// 【入参与结果】构造收 amount / repayAccountId；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方须判 mounted 与账户为空。
class InstallmentCurrentRepayResult {
  const InstallmentCurrentRepayResult({
    required this.amount,
    required this.repayAccountId,
  });

  final double amount;
  final int? repayAccountId;
}

/// 分期·还本期：只问「付款账户」与「本次实还金额」，直达 IF-Z16。
///
/// 与另外三个还款弹层是并列关系，不共享形态标记：本文件不存在
/// 不含任何形态标记字段，也没有实时构成行、违约金参考值与结清规则。
/// 要改这一形态，只看这一个文件。
/// 【所属模块】screens/ledger · 还款弹层（分期·还本期）
/// 【实现功能】带出当期应还额作默认金额，收集付款账户与实还额；取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分；复用的全是抽象公共组件（AppSheetShell / FormSheetContent / SheetFormItem / AzAccountField），不提取业务复用层。
/// 【入参与结果】收 context / 名称 / 建议金额 / 可选标题 / 主表已绑定账户 id；返回 `Future<InstallmentCurrentRepayResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<InstallmentCurrentRepayResult?> showInstallmentCurrentRepaySheet(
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
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? values = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: title ?? '还本期',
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
  return InstallmentCurrentRepayResult(
    amount: amount,
    repayAccountId: repayAccountId,
  );
}
