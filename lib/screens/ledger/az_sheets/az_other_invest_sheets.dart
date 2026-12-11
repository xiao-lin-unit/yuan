part of '../az_sheets.dart';

/// A6「其他投资」一次动作的用户输入。
/// 【所属模块】screens/ledger · 其他投资弹层
/// 【实现功能】承载买入 / 卖出两种动作共用的金额、账户、是否扣款与备注，交给 AzOtherInvestService。
/// 【使用限制】不可变；卖出超过可卖出额度时须用户确认一次，确认后照常记账；debit 只在买入时有意义；不写库。
/// 【入参与结果】构造收 amount / accountId / debit / allowOver / note；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
class AzOtherInvestActionDraft {
  const AzOtherInvestActionDraft({
    required this.amount,
    required this.accountId,
    this.debit = false,
    this.allowOver = false,
    this.note = '',
  });

  final double amount;
  final int accountId;
  final bool debit;

  /// 本次卖出金额超过可卖出额度时，用户已确认按实际发生额记账。
  /// 【所属模块】screens/ledger · 其他投资弹层
  /// 【实现功能】把「继续卖出」这一用户决定带进唯一交易接口，页面不自行放宽校验。
  /// 【使用限制】只作用于 sell；buy 恒为 false。
  /// 【入参与结果】默认 false；确认后置 true；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool allowOver;
  final String note;
}

const String _kA6AmountKey = 'a6Amount';
const String _kA6AccountKey = 'a6AccountId';
const String _kA6DebitKey = 'a6Debit';
const String _kA6NoteKey = 'a6Note';

/// 买入 / 卖出共用一个弹层：只换标题、上限与账户语义；A6 卖出即资金取回。
/// 【所属模块】screens/ledger · 其他投资弹层
/// 【实现功能】按动作类型装配表单项，备注统一置底；买入带「是否从账户扣款」开关，卖出必选到账账户。
/// 【使用限制】账户候选只给流动资金账户；maxAmount 由详情页从共享账本按可卖出额度算出；不写库。
/// 【入参与结果】收 context / 动作类型 / 可卖出额度 / 默认账户；取消返回 null。
/// 【异常与调用方处理】金额越界、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzOtherInvestActionDraft?> showAzOtherInvestActionSheet(
  BuildContext context, {
  required String kind,
  double maxAmount = 0,
  int defaultAccountId = 0,
}) async {
  final bool isBuy = kind == 'buy';
  final String title = isBuy ? '追加买入' : '卖出';
  final String amountLabel = isBuy ? '买入金额' : '卖出金额';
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
      title: title,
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
          key: _kA6AmountKey,
          label: isBuy
              ? amountLabel
              : '$amountLabel（可卖出 ${MoneyFormat.yuan0(maxAmount)}）',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        if (isBuy)
          const SheetFormToggleItem(
            key: _kA6DebitKey,
            label: '本次从账户扣款',
            initialValue: false,
          ),
        SheetFormCustomItem(
          key: _kA6AccountKey,
          label: isBuy ? '扣款账户' : '到账账户',
          isRequired: !isBuy,
          initialValue: defaultAccountId > 0 ? defaultAccountId : null,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId > 0 ? defaultAccountId : null,
            onChanged: onChanged,
            allowEmpty: isBuy,
          ),
        ),
        const SheetFormMultiLineTextItem(
          key: _kA6NoteKey,
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        final double amount =
            double.tryParse(values.text(_kA6AmountKey).trim()) ?? 0;
        if (amount <= 0) throw ArgumentError('请填写大于 0 的金额');
        final Object? raw = values.raw(_kA6AccountKey);
        if (isBuy && values.flag(_kA6DebitKey)) {
          if (raw is! int || raw <= 0) {
            throw ArgumentError('选择扣款时请先选择账户');
          }
        } else if (!isBuy && (raw is! int || raw <= 0)) {
          throw ArgumentError('请选择到账账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw(_kA6AccountKey);
  final double amount =
      double.tryParse(v.text(_kA6AmountKey).trim()) ?? 0;
  bool allowOver = false;
  // 金额不超过可卖出额度 → 直接执行；超过 → 明确弹一次确认。
  // 可卖出额度已含卖出时会自动确认的已到期收益；若仍偏低，多半是
  // 起始日期或周期没对齐，软件不借此禁止用户把真实发生的卖出记进来。
  // 确认后照常写记录、照常入账，市值夹到 0，不打「违规」标记。
  if (!isBuy && maxAmount > 0 && amount > maxAmount + 1e-9) {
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
        primaryLabel: '继续$title',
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
  return AzOtherInvestActionDraft(
    amount: amount,
    accountId: raw is int ? raw : 0,
    debit: isBuy && v.flag(_kA6DebitKey),
    allowOver: allowOver,
    note: v.text(_kA6NoteKey).trim(),
  );
}
