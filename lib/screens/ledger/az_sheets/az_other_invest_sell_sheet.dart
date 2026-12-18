part of '../az_sheets.dart';

/// A6「其他投资」卖出 的用户输入。
/// 【所属模块】screens/ledger · 其他投资弹层（卖出）
/// 【实现功能】承载卖出金额、到账账户、超额确认标记与备注，交给 AzOtherInvestService.sell。
/// 【使用限制】不可变；金额单位元；allowOver 只在用户确认超额后为 true；不写库。
/// 【入参与结果】构造收 amount / accountId / allowOver / note；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
class AzOtherInvestSellDraft {
  const AzOtherInvestSellDraft({
    required this.amount,
    required this.accountId,
    required this.allowOver,
    this.note = '',
  });

  final double amount;
  final int accountId;

  /// 本次卖出金额超过可卖出额度时，用户已确认按实际发生额记账。
  /// 【所属模块】screens/ledger · 其他投资弹层（卖出）
  /// 【实现功能】把「继续卖出」这一用户决定带进唯一交易接口，页面不自行放宽校验。
  /// 【使用限制】只作用于卖出；确认后置 true；消费方只读。
  /// 【入参与结果】默认由弹层确认流程给出；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool allowOver;
  final String note;
}

/// A6「其他投资」卖出：只问金额与到账账户，超额时确认一次。
///
/// 与「追加买入」是并列的两个组件，本文件不含动作类型一类形态标记，
/// 也不挂买入专属的扣款开关。要改卖出，只看这一个文件。
/// 【所属模块】screens/ledger · 其他投资弹层（卖出）
/// 【实现功能】带出可卖出额度作金额提示，必选到账账户；金额超额度时弹一次确认，确认后照常记账（市值夹到 0、不打违规标记）；取消返回 null。
/// 【使用限制】账户候选只给流动资金账户；maxAmount 由详情页从共享账本按可卖出额度算出；不写库；复用的全是抽象公共组件（AppSheetShell / FormSheetContent / SheetFormItem / ConfirmSheetContent / AzAccountField）。
/// 【入参与结果】收 context / 可卖出额度 / 默认账户 id；返回 `Future<AzOtherInvestSellDraft?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】金额越界、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzOtherInvestSellDraft?> showAzOtherInvestSellSheet(
  BuildContext context, {
  required double maxAmount,
  int defaultAccountId = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null && !a.archived && a.kind.dbValue == 'liquid')
      .toList(growable: false);
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '卖出',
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
        SheetFormSingleLineTextItem(
          key: 'a6SellAmount',
          label: '卖出金额（可卖出 ${MoneyFormat.yuan0(maxAmount)}）',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormCustomItem(
          key: 'a6SellAccountId',
          label: '到账账户',
          isRequired: true,
          initialValue: defaultAccountId > 0 ? defaultAccountId : null,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId > 0 ? defaultAccountId : null,
            onChanged: onChanged,
            allowEmpty: false,
          ),
        ),
        const SheetFormMultiLineTextItem(
          key: 'a6SellNote',
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        final Object? raw = values.raw('a6SellAccountId');
        if (raw is! int || raw <= 0) {
          throw ArgumentError('请选择到账账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw('a6SellAccountId');
  final double amount =
      double.tryParse(v.text('a6SellAmount').trim()) ?? 0;
  bool allowOver = false;
  // 金额不超过可卖出额度 → 直接执行；超过 → 明确弹一次确认。
  // 可卖出额度已含卖出时会自动确认的已到期收益；若仍偏低，多半是
  // 起始日期或周期没对齐，软件不借此禁止用户把真实发生的卖出记进来。
  // 确认后照常写记录、照常入账，市值夹到 0，不打「违规」标记。
  if (maxAmount > 0 && amount > maxAmount + 1e-9) {
    bool confirmed = false;
    await AppSheetShell.show<void>(
      context,
      barrierDismissible: false,
      header: SheetHeader(
        title: '超出可卖出额度',
        centered: true,
        leading: const SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '本次金额超过可卖出额度',
        description: '本次卖出 ${MoneyFormat.yuan(amount)}，'
            '账面可卖出额度为 ${MoneyFormat.yuan(maxAmount)}。'
            '可能是起始日期或收益周期还没对齐；'
            '继续将按实际发生金额记账，市值不会记成负数。',
        secondaryLabel: '取消',
        primaryLabel: '继续卖出',
        icon: AppIcons.warning,
        intent: SheetIntent.warning,
        onPrimaryAsync: () async {
          confirmed = true;
        },
      ),
    );
    if (!confirmed) return null;
    allowOver = true;
  }
  return AzOtherInvestSellDraft(
    amount: amount,
    accountId: raw is int ? raw : 0,
    allowOver: allowOver,
    note: v.text('a6SellNote').trim(),
  );
}
