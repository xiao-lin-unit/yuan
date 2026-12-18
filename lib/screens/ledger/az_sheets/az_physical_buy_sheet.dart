part of '../az_sheets.dart';

/// A7~A11 再次买入 的用户输入。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（再次买入）
/// 【实现功能】承载买入金额、发生日期、扣款账户、本次占比与备注，交给 AzPhysicalTradeService。
/// 【使用限制】不可变；不写库；金额与账户合法性由弹层 onSubmit 与服务双重校验。
/// 【入参与结果】构造收各字段；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzPhysicalBuyDraft {
  const AzPhysicalBuyDraft({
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
  /// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（再次买入）
  /// 【实现功能】把「本次买入占比」带进唯一交易接口，由服务与已有占比相加。
  /// 【使用限制】不可变；未要求输入占比时为 null；消费方只读。
  /// 【入参与结果】构造默认 null；合法性由弹层 onSubmit 与服务双重校验。
  /// 【异常与调用方处理】不抛异常。
  final double? shareRatio;
  final String note;
}

/// A7~A11「再次买入」：金额、发生日期、扣款账户与备注；需要时多一项本次占比。
///
/// 与「卖出」「登记出租」是并列的三个组件，本文件不含动作类型一类
/// 形态标记，也不挂卖出专属的按估值固定金额与处置说明。要改买入，只看这一个文件。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（再次买入）
/// 【实现功能】收集买入金额、发生日期、扣款账户与备注；策略声明要累加占比时多一项「本次买入占比（%）」，提交时换算成小数。
/// 【使用限制】账户候选只给储蓄账户；requiresShareRatio 由类型策略推导，是「这类资产要不要累加占比」的业务事实，不是形态标记；不写库；调用方须已用策略确认该类型支持买入；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 默认账户 id / 是否要占比；取消返回 null。
/// 【异常与调用方处理】金额越界、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzPhysicalBuyDraft?> showAzPhysicalBuySheet(
  BuildContext context, {
  int defaultAccountId = 0,
  bool requiresShareRatio = false,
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
          key: 'physicalAmount',
          label: '买入金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        if (requiresShareRatio)
          const SheetFormSingleLineTextItem(
            key: 'physicalRatio',
            label: '本次买入占比（%）',
            isRequired: true,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            validator: _positive,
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
          label: '扣款账户',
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
      ],
      onSubmit: (SheetFormValues values) async {
        final double amount =
            double.tryParse(values.text('physicalAmount').trim()) ?? 0;
        if (amount <= 0) throw ArgumentError('请填写大于 0 的金额');
        if (requiresShareRatio) {
          final double ratio =
              double.tryParse(values.text('physicalRatio').trim()) ?? 0;
          if (ratio <= 0) throw ArgumentError('请填写大于 0 的本次买入占比');
        }
        if (values.raw('physicalAccountId') is! int) {
          throw ArgumentError('请选择资金账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw('physicalAccountId');
  final Object? dateRaw = v.raw('physicalDate');
  return AzPhysicalBuyDraft(
    amount: double.tryParse(v.text('physicalAmount').trim()) ?? 0,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
        dateRaw is int ? dateRaw : todayMs),
    accountId: raw is int ? raw : 0,
    shareRatio: requiresShareRatio
        ? (double.tryParse(v.text('physicalRatio').trim()) ?? 0) / 100
        : null,
    note: v.text('physicalNote').trim(),
  );
}
