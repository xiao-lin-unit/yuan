part of '../az_sheets.dart';

/// A6「其他投资」追加买入 的用户输入。
/// 【所属模块】screens/ledger · 其他投资弹层（追加买入）
/// 【实现功能】承载买入金额、是否从账户扣款、扣款账户与备注，交给 AzOtherInvestService.buy。
/// 【使用限制】不可变；金额单位元；debit 为 false 时 accountId 可为空；不写库。
/// 【入参与结果】构造收 amount / debit / accountId / note；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
class AzOtherInvestBuyDraft {
  const AzOtherInvestBuyDraft({
    required this.amount,
    required this.debit,
    required this.accountId,
    this.note = '',
  });

  final double amount;
  final bool debit;
  final int accountId;
  final String note;
}

/// A6「其他投资」追加买入：只问金额、是否扣款与扣款账户。
///
/// 与「卖出」是并列的两个组件，本文件不含动作类型一类形态标记，
/// 也不挂卖出专属的可卖出额度提示与超额确认。要改买入，只看这一个文件。
/// 【所属模块】screens/ledger · 其他投资弹层（追加买入）
/// 【实现功能】收集买入金额、扣款开关、扣款账户与备注；扣款开启时必须选账户；取消返回 null。
/// 【使用限制】账户候选只给流动资金账户；不写库；复用的全是抽象公共组件（AppSheetShell / FormSheetContent / SheetFormItem / AzAccountField）。
/// 【入参与结果】收 context / 默认账户 id；返回 `Future<AzOtherInvestBuyDraft?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】金额越界、扣款未选账户抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzOtherInvestBuyDraft?> showAzOtherInvestBuySheet(
  BuildContext context, {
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
      title: '追加买入',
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
        const SheetFormSingleLineTextItem(
          key: 'a6BuyAmount',
          label: '买入金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        const SheetFormToggleItem(
          key: 'a6BuyDebit',
          label: '本次从账户扣款',
          initialValue: false,
        ),
        SheetFormCustomItem(
          key: 'a6BuyAccountId',
          label: '扣款账户',
          initialValue: defaultAccountId > 0 ? defaultAccountId : null,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId > 0 ? defaultAccountId : null,
            onChanged: onChanged,
            allowEmpty: true,
          ),
        ),
        const SheetFormMultiLineTextItem(
          key: 'a6BuyNote',
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        if (values.flag('a6BuyDebit')) {
          final Object? raw = values.raw('a6BuyAccountId');
          if (raw is! int || raw <= 0) {
            throw ArgumentError('选择扣款时请先选择账户');
          }
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw('a6BuyAccountId');
  return AzOtherInvestBuyDraft(
    amount: double.tryParse(v.text('a6BuyAmount').trim()) ?? 0,
    debit: v.flag('a6BuyDebit'),
    accountId: raw is int ? raw : 0,
    note: v.text('a6BuyNote').trim(),
  );
}
