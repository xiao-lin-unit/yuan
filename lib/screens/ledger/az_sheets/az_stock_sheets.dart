part of '../az_sheets.dart';
Future<AzStockActionDraft?> _showAzStockActionSheet(
  BuildContext context, {
  required String title,
  required List<SheetFormItem> items,
  bool withDebit = false,
}) async {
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
      items: items,
      onSubmit: (SheetFormValues values) async {
        final double? price =
            double.tryParse(values.text(_kStockPriceKey).trim());
        final double? qty =
            double.tryParse(values.text(_kStockQtyKey).trim());
        if ((price ?? 0) <= 0 || (qty ?? 0) <= 0) {
          throw ArgumentError('请填写大于 0 的单价与数量');
        }
        final double? fee = double.tryParse(values.text(_kStockFeeKey).trim());
        if (fee != null && fee < 0) {
          throw ArgumentError('手续费不能为负');
        }
        if (withDebit &&
            values.flag(_kStockDebitKey) &&
            values.raw(_kStockAccountKey) is! int) {
          throw ArgumentError('扣款时请先选择投资账户');
        }
      },
    ),
  );
  if (v == null) return null;
  return AzStockActionDraft(
    price: double.parse(v.text(_kStockPriceKey).trim()),
    quantity: double.parse(v.text(_kStockQtyKey).trim()),
    fee: double.tryParse(v.text(_kStockFeeKey).trim()) ?? 0,
    debit: withDebit ? v.flag(_kStockDebitKey) : true,
    accountId: v.raw(_kStockAccountKey) is int
        ? v.raw(_kStockAccountKey) as int
        : null,
  );
}

/// 再次买入：买入单价、本次买入数量、手续费、是否从绑定账户扣款。
/// 【所属模块】screens/ledger · 股票交易弹层
/// 【实现功能】收集一次新买入的参数；默认扣款，可关闭成历史批次补录。
/// 【使用限制】账户候选只给 K4 投资账户；不写库。
/// 【入参与结果】收 context / 默认账户 id；返回 Future<AzStockActionDraft?>，取消返回 null。
/// 【异常与调用方处理】写库异常由 AzStockTradeService 上抛，本弹层只做字段校验。
Future<AzStockActionDraft?> showAzStockBuySheet(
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
  return _showAzStockActionSheet(
    context,
    title: '再次买入',
    withDebit: true,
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
  );
}

/// 卖出：卖出单价、卖出数量、手续费、到账账户；卖出资金自动划入该账户。
Future<AzStockActionDraft?> showAzStockSellSheet(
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
  return _showAzStockActionSheet(
    context,
    title: '卖出',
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
  );
}

/// 一次 A3「借出的钱」收回的用户输入。
/// 【所属模块】screens/ledger · A3 收回弹层
/// 【实现功能】承载本次收回金额、方式、日期与备注，交给 AzAssetLoanService 拆分本金 / 利息。
/// 【使用限制】不可变；金额单位元；方式只取 AzLoanRepayMethod 两值；不写库。
/// 【入参与结果】构造收 amount / method / repaidAt / note；消费方只读。
/// 【异常与调用方处理】不抛异常；非法金额由弹层 onSubmit 与服务双重校验。
Future<AzStockActionDraft?> showAzStockPriceSheet(BuildContext context) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '更新实时价',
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
      items: const <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: _kStockPriceKey,
          label: '实时价',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      onSubmit: null,
    ),
  );
  if (v == null) return null;
  final double? p = double.tryParse(v.text(_kStockPriceKey).trim());
  return AzStockActionDraft(
    price: p ?? 0,
    quantity: 1,
    fee: 0,
  );
}

String _qtyText(double v) => v.toStringAsFixed(0);
