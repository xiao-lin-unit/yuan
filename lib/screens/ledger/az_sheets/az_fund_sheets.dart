part of '../az_sheets.dart';
Future<AzFundBuyDraft?> showAzFundBuySheet(
  BuildContext context, {
  int defaultAccountId = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'liquid')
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
          key: _kFundNavKey,
          label: '买入净值',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        const SheetFormSingleLineTextItem(
          key: _kFundAmountKey,
          label: '买入金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormSingleLineTextItem(
          key: _kFundRateKey,
          label: '买入费率（%）',
          isRequired: true,
          initialValue: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final double? d = double.tryParse(s.trim());
            if (d == null || d < 0) return '请填不小于 0 的数字';
            if (d >= 100) return '买入费率须小于 100%';
            return null;
          },
        ),
        SheetFormCustomItem(
          key: _kFundAccountKey,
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
          key: _kFundDebitKey,
          label: '从扣款账户扣款',
          initialValue: true,
          infoMessage:
              '关＝只补登一条历史买入批次，不从账户扣款；'
              '开＝按买入金额从扣款账户出账，成本净值按加权平均重算。',
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        if (values.flag(_kFundDebitKey) &&
            values.raw(_kFundAccountKey) is! int) {
          throw ArgumentError('扣款时请先选择账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final double nav = double.tryParse(v.text(_kFundNavKey).trim()) ?? 0;
  final double amount = double.tryParse(v.text(_kFundAmountKey).trim()) ?? 0;
  final double pct = double.tryParse(v.text(_kFundRateKey).trim()) ?? 0;
  if (nav <= 0 || amount <= 0) return null;
  return AzFundBuyDraft(
    nav: nav,
    amount: amount,
    feeRate: pct / 100.0,
    debit: v.flag(_kFundDebitKey),
    accountId: v.raw(_kFundAccountKey) is int
        ? v.raw(_kFundAccountKey) as int
        : null,
  );
}

/// 一次基金「卖出」的用户输入；净额与 FIFO 分摊由服务算，不在这里问。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】承载卖出净值、卖出份额、赎回费与到账账户，交给 AzFundTradeService.sell。
/// 【使用限制】不可变；quantity 不得超过持有份额；超过已解锁份额须用户确认；不写库。
/// 【入参与结果】构造收 nav / quantity / fee / accountId / allowLocked；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
Future<AzFundSellDraft?> showAzFundSellSheet(
  BuildContext context, {
  int defaultAccountId = 0,
  double totalQuantity = 0,
  double sellable = 0,
  double locked = 0,
  DateTime? nextUnlockAt,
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
        const SheetFormSingleLineTextItem(
          key: _kFundSellNavKey,
          label: '卖出净值',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormSingleLineTextItem(
          key: _kFundSellQtyKey,
          label: totalQuantity > 0
              ? '卖出份额（最多 ${_qtyText2(totalQuantity)} 份）'
              : '卖出份额',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final String? base = _positive(s);
            if (base != null) return base;
            if (totalQuantity > 0 &&
                double.parse(s.trim()) > totalQuantity) {
              return '不能超过持有份额';
            }
            return null;
          },
        ),
        SheetFormSingleLineTextItem(
          key: _kFundSellFeeKey,
          label: '赎回费',
          initialValue: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final double? d = double.tryParse(s.trim());
            if (s.trim().isNotEmpty && (d == null || d < 0)) {
              return '请填不小于 0 的数字';
            }
            return null;
          },
        ),
        SheetFormCustomItem(
          key: _kFundSellAccountKey,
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
      ],
      onSubmit: (SheetFormValues values) async {
        final Object? raw = values.raw(_kFundSellAccountKey);
        if (raw is! int || raw <= 0) {
          throw ArgumentError('请选择到账账户');
        }
        final double nav =
            double.tryParse(values.text(_kFundSellNavKey).trim()) ?? 0;
        final double qty =
            double.tryParse(values.text(_kFundSellQtyKey).trim()) ?? 0;
        final double fee =
            double.tryParse(values.text(_kFundSellFeeKey).trim()) ?? 0;
        if (nav <= 0 || qty <= 0) {
          throw ArgumentError('请填写大于 0 的卖出净值与份额');
        }
        if (totalQuantity > 0 && qty > totalQuantity) {
          throw ArgumentError('不能超过持有份额');
        }
        if (nav * qty - fee <= 0) {
          throw ArgumentError('赎回费不能大于等于赎回金额');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw(_kFundSellAccountKey);
  if (raw is! int || raw <= 0) return null;
  final double nav = double.tryParse(v.text(_kFundSellNavKey).trim()) ?? 0;
  final double qty = double.tryParse(v.text(_kFundSellQtyKey).trim()) ?? 0;
  final double fee = double.tryParse(v.text(_kFundSellFeeKey).trim()) ?? 0;
  bool allowLocked = false;
  // 卖出数量不超过已解锁份额 → 直接执行；超过 → 明确弹一次确认，
  // 取消就整笔放弃，确认才让服务放宽封闭期校验。
  if (qty > sellable + 1e-9) {
    bool confirmed = false;
    await AppSheetShell.show<void>(
      context,
      barrierDismissible: false,
      header: SheetHeader(
        title: '封闭期份额',
        centered: true,
        leading: const SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '有份额仍在封闭期内',
        description: '本次卖出 ${_qtyText2(qty)} 份，其中 '
            '${_qtyText2(qty - sellable)} 份仍在封闭期内'
            '（当前共 ${_qtyText2(locked)} 份未解锁'
            '${nextUnlockAt == null ? '' : '，最近解锁日 ${_fundDateText(nextUnlockAt!)}'}）。'
            '继续卖出将一并赎回这些份额。',
        secondaryLabel: '取消',
        primaryLabel: '继续卖出',
        icon: AppIcons.locked,
        intent: SheetIntent.warning,
        onPrimaryAsync: () async {
          confirmed = true;
        },
      ),
    );
    if (!confirmed) return null;
    allowLocked = true;
  }
  return AzFundSellDraft(
    nav: nav,
    quantity: qty,
    fee: fee,
    accountId: raw,
    allowLocked: allowLocked,
  );
}

/// 毫秒时间戳无关的日期文案，只用于封闭期确认框。
String _fundDateText(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 当前净值由用户自己填，不联网查询；基金列是 NOT NULL，必须大于 0。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】带出旧净值，收一个新净值交给 AzFundTradeService.updateCurrentNav。
/// 【使用限制】不允许清空；不写库。
/// 【入参与结果】收 context / 当前净值；取消返回 null，确认返回 double。
/// 【异常与调用方处理】非法数值由 validator 与 onSubmit 拦截；写库异常由服务上抛。
Future<double?> showAzFundNavSheet(
  BuildContext context, {
  required double currentNav,
}) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '更新当前净值',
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
          key: _kFundNavKey,
          label: '当前净值',
          isRequired: true,
          initialValue: currentNav > 0
              ? currentNav.toStringAsFixed(4).replaceAll(RegExp(r'0+$'), '')
                  .replaceAll(RegExp(r'\.$'), '')
              : '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
      ],
      onSubmit: null,
    ),
  );
  if (v == null) return null;
  final double nav = double.tryParse(v.text(_kFundNavKey).trim()) ?? 0;
  return nav > 0 ? nav : null;
}

String _qtyText2(double v) =>
    v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

/// 实时价：用户自己填，不联网查询；清空表示暂不估值。
String? _positive(String v) {
  final double? d = double.tryParse(v.trim());
  if (d == null || d <= 0) return '请填写大于 0 的数字';
  return null;
}

String? _maxQty(String v, double max) {
  final String? base = _positive(v);
  if (base != null) return base;
  if (max > 0 && double.parse(v.trim()) > max) {
    return '不能超过剩余持股数';
  }
  return null;
}


/// 还款动作弹层：常规还本期 / 主动提前还款 / 分期提前结清共用一张表。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】带出当期应还额作默认金额，收集实还金额与全部动作开关，取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该不该收违约金；结清规则五值由业务层校验。
/// 【入参与结果】收 context / 名称 / 是否分期 / 建议金额 / 主表已绑定账户 id；返回 Future<AzRepaySheetResult?>，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方须提示先建账户；写库异常由 AzRepaymentService 上抛。