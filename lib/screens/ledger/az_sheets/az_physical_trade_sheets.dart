part of '../az_sheets.dart';

/// 一次 A7~A11 交易动作的用户输入。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层
/// 【实现功能】承载金额、发生日期、资金账户与备注，交给 AzPhysicalTradeService。
/// 【使用限制】不可变；不写库；金额与账户合法性由弹层 onSubmit 与服务双重校验。
/// 【入参与结果】构造收各字段；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzPhysicalTradeDraft {
  const AzPhysicalTradeDraft({
    required this.amount,
    required this.occurredAt,
    required this.accountId,
    this.shareRatio,
    this.note = '',
  });

  final double amount;
  final DateTime occurredAt;
  final int accountId;

  /// 本次买入占比，写小数（5% → 0.05）；只有策略声明要累加占比的类型才带。
  /// 【所属模块】screens/ledger · 实物经营其他资产交易弹层
  /// 【实现功能】把「本次买入占比」带进唯一交易接口，由服务与已有占比相加。
  /// 【使用限制】不可变；未要求输入占比时为 null；消费方只读。
  /// 【入参与结果】构造默认 null；合法性由弹层 onSubmit 与服务双重校验。
  /// 【异常与调用方处理】不抛异常。
  final double? shareRatio;
  final String note;
}

const String _kPhysicalAmountKey = 'physicalAmount';
const String _kPhysicalDateKey = 'physicalDate';
const String _kPhysicalAccountKey = 'physicalAccountId';
const String _kPhysicalNoteKey = 'physicalNote';
const String _kPhysicalRatioKey = 'physicalRatio';

/// A7~A11 三类动作共用的弹层：只换标题、金额文案与账户语义。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层
/// 【实现功能】按动作装配表单项，备注统一置底；买入为扣款账户，卖出 / 出租为到账账户；经营资产再次买入多一项本次占比，按估值卖出时金额只读展示，整笔卖出补一条处置说明。
/// 【使用限制】账户候选只给储蓄账户；不写库；调用方须已用策略确认该类型支持此 kind；requiresShareRatio / fixedAmount 由策略声明推导。
/// 【入参与结果】收 context / 动作 code / 类型给的中文叫法 / 默认账户 id / 是否要占比 / 按估值卖出的固定金额；取消返回 null。
/// 【异常与调用方处理】金额越界、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzPhysicalTradeDraft?> showAzPhysicalTradeSheet(
  BuildContext context, {
  required String kind,
  required String label,
  int defaultAccountId = 0,
  bool requiresShareRatio = false,
  double? fixedAmount,
  bool disposeOnSell = false,
}) async {
  final String title = switch (kind) {
    'buy' => '再次买入',
    'sell' => '卖出',
    _ => '登记出租',
  };
  final String amountLabel = switch (kind) {
    'buy' => '买入金额',
    'sell' => '卖出金额',
    _ => '租金金额',
  };
  final int todayMs = DateTime.now().millisecondsSinceEpoch;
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
        if (fixedAmount == null)
          SheetFormSingleLineTextItem(
            key: _kPhysicalAmountKey,
            label: amountLabel,
            isRequired: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _positive,
          )
        else
          SheetFormCustomItem(
            key: _kPhysicalAmountKey,
            label: '卖出金额（按当前估值）',
            initialValue: fixedAmount,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                Text(MoneyFormat.yuan(fixedAmount)),
          ),
        if (requiresShareRatio)
          SheetFormSingleLineTextItem(
            key: _kPhysicalRatioKey,
            label: '本次买入占比（%）',
            isRequired: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _positive,
          ),
        SheetFormCustomItem(
          key: _kPhysicalDateKey,
          label: '发生日期',
          isRequired: true,
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        SheetFormCustomItem(
          key: _kPhysicalAccountKey,
          label: kind == 'buy' ? '扣款账户' : '到账账户',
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
          key: _kPhysicalNoteKey,
          label: '备注',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ),
        if (disposeOnSell)
          const SheetFormNoteItem(
            key: 'physicalDisposeNote',
            text: '卖出后该资产不再存在，历史记录与累计收益仍可追溯。',
            centered: true,
            align: TextAlign.center,
          ),
      ],
      onSubmit: (SheetFormValues values) async {
        final double amount = fixedAmount ??
            (double.tryParse(values.text(_kPhysicalAmountKey).trim()) ?? 0);
        if (amount <= 0) throw ArgumentError('请填写大于 0 的金额');
        if (requiresShareRatio) {
          final double ratio =
              double.tryParse(values.text(_kPhysicalRatioKey).trim()) ?? 0;
          if (ratio <= 0) throw ArgumentError('请填写大于 0 的本次买入占比');
        }
        final Object? raw = values.raw(_kPhysicalAccountKey);
        if (raw is! int || raw <= 0) throw ArgumentError('请选择资金账户');
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw(_kPhysicalAccountKey);
  final Object? dateRaw = v.raw(_kPhysicalDateKey);
  return AzPhysicalTradeDraft(
    amount: fixedAmount ??
        (double.tryParse(v.text(_kPhysicalAmountKey).trim()) ?? 0),
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
        dateRaw is int ? dateRaw : todayMs),
    accountId: raw is int ? raw : 0,
    shareRatio: requiresShareRatio
        ? (double.tryParse(v.text(_kPhysicalRatioKey).trim()) ?? 0) / 100
        : null,
    note: v.text(_kPhysicalNoteKey).trim(),
  );
}
