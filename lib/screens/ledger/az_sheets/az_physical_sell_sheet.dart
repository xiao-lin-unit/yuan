part of '../az_sheets.dart';

/// A7~A11 卖出 的用户输入。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（卖出）
/// 【实现功能】承载卖出金额、发生日期、到账账户与备注，交给 AzPhysicalTradeService。
/// 【使用限制】不可变；不写库；金额与账户合法性由弹层 onSubmit 与服务双重校验。
/// 【入参与结果】构造收各字段；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzPhysicalSellDraft {
  const AzPhysicalSellDraft({
    required this.amount,
    required this.occurredAt,
    required this.accountId,
    this.note = '',
  });

  final double amount;
  final DateTime occurredAt;
  final int accountId;
  final String note;
}

/// A7~A11「卖出」：金额、发生日期、到账账户与备注；按估值卖出时金额只读。
///
/// 与「再次买入」「登记出租」是并列的三个组件，本文件不含动作类型一类
/// 形态标记，也不挂买入专属的占比输入。要改卖出，只看这一个文件。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（卖出）
/// 【实现功能】收集卖出金额、发生日期、到账账户与备注；策略声明按当前估值卖出时金额只读展示；整笔卖出的类型补一条处置说明。
/// 【使用限制】账户候选只给储蓄账户；fixedAmount / disposeOnSell 由类型策略推导，是这类资产怎么卖的业务事实，不是形态标记；不写库；调用方须已用策略确认该类型支持卖出；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 默认账户 id / 按估值卖出的固定金额 / 卖出后是否处置资产；取消返回 null。
/// 【异常与调用方处理】金额越界、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzPhysicalSellDraft?> showAzPhysicalSellSheet(
  BuildContext context, {
  int defaultAccountId = 0,
  double? fixedAmount,
  bool disposeOnSell = false,
}) async {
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
        if (fixedAmount == null)
          const SheetFormSingleLineTextItem(
            key: 'physicalAmount',
            label: '卖出金额',
            isRequired: true,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            validator: _positive,
          )
        else
          SheetFormCustomItem(
            key: 'physicalAmount',
            label: '卖出金额（按当前估值）',
            initialValue: fixedAmount,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                Text(MoneyFormat.yuan(fixedAmount)),
          ),
        SheetFormCustomItem(
          key: 'physicalDate',
          label: '发生日期',
          isRequired: true,
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        SheetFormCustomItem(
          key: 'physicalAccountId',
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
          key: 'physicalNote',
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
            (double.tryParse(values.text('physicalAmount').trim()) ?? 0);
        if (amount <= 0) throw ArgumentError('请填写大于 0 的金额');
        if (values.raw('physicalAccountId') is! int) {
          throw ArgumentError('请选择资金账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw('physicalAccountId');
  final Object? dateRaw = v.raw('physicalDate');
  return AzPhysicalSellDraft(
    amount: fixedAmount ??
        (double.tryParse(v.text('physicalAmount').trim()) ?? 0),
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
        dateRaw is int ? dateRaw : todayMs),
    accountId: raw is int ? raw : 0,
    note: v.text('physicalNote').trim(),
  );
}
