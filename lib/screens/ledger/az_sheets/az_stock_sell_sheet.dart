part of '../az_sheets.dart';

/// 卖出：卖出单价、卖出数量、手续费、到账账户；卖出资金自动划入该账户。
/// 卖出：卖出单价、卖出数量、手续费、到账账户；卖出资金自动划入该账户。
///
/// 与「再次买入」并列，本函数不含扣款开关，也不复用买入的弹层骨架。
/// 【所属模块】screens/ledger · 股票交易弹层（卖出）
/// 【实现功能】收集一次卖出的参数，卖出数量不超过当前持股数；返回 `AzStockSellDraft?`。
/// 【使用限制】账户候选只给 K4 投资账户；到账账户必选；不写库；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 默认账户 id / 最多可卖数量；返回 `Future<AzStockSellDraft?>`，取消返回 null。
/// 【异常与调用方处理】写库异常由 AzStockTradeService 上抛，本弹层只做字段校验。
Future<AzStockSellDraft?> showAzStockSellSheet(
  BuildContext context, {
  int defaultAccountId = 0,
  double maxQuantity = 0,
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
        const SheetFormSingleLineTextItem(
          key: _kStockPriceKey,
          label: '卖出单价',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormSingleLineTextItem(
          key: _kStockQtyKey,
          label: maxQuantity > 0
              ? '卖出数量（最多 ${_qtyText(maxQuantity)}）'
              : '卖出数量',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) => _maxQty(s, maxQuantity),
        ),
        const SheetFormSingleLineTextItem(
          key: _kStockFeeKey,
          label: '手续费',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
        ),
        SheetFormCustomItem(
          key: _kStockAccountKey,
          label: '到账账户',
          initialValue: defaultAccountId > 0 ? defaultAccountId : null,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId > 0 ? defaultAccountId : null,
            onChanged: onChanged,
            allowEmpty: false,
          ),
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        if (values.raw(_kStockAccountKey) is! int) {
          throw ArgumentError('请选择到账账户');
        }
      },
    ),
  );
  if (v == null) return null;
  return AzStockSellDraft(
    price: double.tryParse(v.text(_kStockPriceKey).trim()) ?? 0,
    quantity: double.tryParse(v.text(_kStockQtyKey).trim()) ?? 0,
    fee: double.tryParse(v.text(_kStockFeeKey).trim()) ?? 0,
    accountId: v.raw(_kStockAccountKey) is int
        ? v.raw(_kStockAccountKey) as int
        : null,
  );
}
