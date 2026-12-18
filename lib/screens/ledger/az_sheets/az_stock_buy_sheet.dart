part of '../az_sheets.dart';

/// 再次买入：买入单价、本次买入数量、手续费、是否从绑定账户扣款。
///
/// 与「卖出」「更新实时价」是并列的三个组件，本文件不再有按外部字段清单与开关
/// 切换形态的业务复用骨架。要改买入，只看这一个函数。
/// 【所属模块】screens/ledger · 股票交易弹层（再次买入）
/// 【实现功能】收集一次新买入的参数；默认扣款，可关闭成历史批次补录；返回 `AzStockBuyDraft?`。
/// 【使用限制】账户候选只给 K4 投资账户；不写库；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 默认账户 id；返回 `Future<AzStockBuyDraft?>`，取消返回 null。
/// 【异常与调用方处理】写库异常由 AzStockTradeService 上抛，本弹层只做字段校验。
Future<AzStockBuyDraft?> showAzStockBuySheet(
  BuildContext context, {
  int defaultAccountId = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'investment')
      .toList(growable: false);
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '再次买入',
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
          key: _kStockPriceKey,
          label: '买入单价',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        const SheetFormSingleLineTextItem(
          key: _kStockQtyKey,
          label: '本次买入数量',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        const SheetFormSingleLineTextItem(
          key: _kStockFeeKey,
          label: '手续费（佣金）',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
        ),
        SheetFormCustomItem(
          key: _kStockAccountKey,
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
        const SheetFormToggleItem(
          key: _kStockDebitKey,
          label: '从扣款账户扣款',
          initialValue: true,
          infoMessage: _kStockBuyAgainTip,
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        if (values.flag(_kStockDebitKey) &&
            values.raw(_kStockAccountKey) is! int) {
          throw ArgumentError('扣款时请先选择投资账户');
        }
      },
    ),
  );
  if (v == null) return null;
  return AzStockBuyDraft(
    price: double.tryParse(v.text(_kStockPriceKey).trim()) ?? 0,
    quantity: double.tryParse(v.text(_kStockQtyKey).trim()) ?? 0,
    fee: double.tryParse(v.text(_kStockFeeKey).trim()) ?? 0,
    debit: v.flag(_kStockDebitKey),
    accountId: v.raw(_kStockAccountKey) is int
        ? v.raw(_kStockAccountKey) as int
        : null,
  );
}
