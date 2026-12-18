part of '../az_sheets.dart';

/// A7~A11 登记出租 的用户输入。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（登记出租）
/// 【实现功能】承载租金金额、出租起止日、到账日、到账账户与备注，交给 AzPhysicalTradeService。
/// 【使用限制】不可变；不写库；`period` 是由起止日算出的只读期间文本，供历史记录展示；金额与账户合法性由弹层 onSubmit 与服务双重校验。
/// 【入参与结果】构造收各字段；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzPhysicalRentDraft {
  const AzPhysicalRentDraft({
    required this.amount,
    required this.occurredAt,
    required this.accountId,
    required this.period,
    this.note = '',
  });

  final double amount;
  final DateTime occurredAt;
  final int accountId;

  /// 本次租金覆盖的出租期间（如 `2026-12-01 ~ 2027-02-28（共 90 天）`）。
  final String period;
  final String note;
}

/// A7~A11「登记出租」：租金金额、出租起止日、到账日、到账账户与备注。
///
/// 与「再次买入」「卖出」是并列的三个组件，本文件不含动作类型一类
/// 形态标记，也不挂买入占比、卖出估值与处置说明。要改出租，只看这一个文件。
/// 出租不排期、不处理中途退租：用户实际收到多长时间的租金，就登记一个
/// 「起始日 ~ 截止日」，期间文本由软件算出写进交易记录的 `period` 列。
/// 【所属模块】screens/ledger · 实物经营其他资产交易弹层（登记出租）
/// 【实现功能】收集租金金额、出租起止日、到账日、到账账户与备注；起止日下方实时给出覆盖天数与期间预览；取消返回 null。
/// 【使用限制】账户候选只给储蓄账户；不写库；调用方须已用策略确认该类型支持出租；复用的全是抽象公共组件。
/// 【入参与结果】收 context / 默认账户 id；取消返回 null。
/// 【异常与调用方处理】金额越界、截止日早于起始日、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzPhysicalRentDraft?> showAzPhysicalRentSheet(
  BuildContext context, {
  int defaultAccountId = 0,
}) async {
  final int todayMs = DateTime.now().millisecondsSinceEpoch;
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null && !a.archived && a.kind.dbValue == 'liquid')
      .toList(growable: false);
  final FormSheetDynamicController controller = FormSheetDynamicController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '登记出租',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetDynamicContent(
      controller: controller,
      dynamicRows: <SheetFormDynamicRow>[
        SheetFormDynamicRow(
          afterKey: 'physicalEndDate',
          builder: (SheetFormValues v) =>
              _rentPeriodCaption(v, todayMs),
        ),
      ],
      items: <SheetFormItem>[
        const SheetFormSingleLineTextItem(
          key: 'physicalAmount',
          label: '租金金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormCustomItem(
          key: 'physicalStartDate',
          label: '出租起始日',
          isRequired: true,
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        SheetFormCustomItem(
          key: 'physicalEndDate',
          label: '出租截止日',
          isRequired: true,
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        SheetFormCustomItem(
          key: 'physicalDate',
          label: '到账日期',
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
      ],
      onSubmit: (SheetFormValues values) async {
        final double amount =
            double.tryParse(values.text('physicalAmount').trim()) ?? 0;
        if (amount <= 0) throw ArgumentError('请填写大于 0 的金额');
        if (values.raw('physicalAccountId') is! int) {
          throw ArgumentError('请选择资金账户');
        }
        final int start = _dateRaw(values.raw('physicalStartDate'), todayMs);
        final int end = _dateRaw(values.raw('physicalEndDate'), todayMs);
        if (end < start) throw ArgumentError('出租截止日不能早于起始日');
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw('physicalAccountId');
  final int start = _dateRaw(v.raw('physicalStartDate'), todayMs);
  final int end = _dateRaw(v.raw('physicalEndDate'), todayMs);
  return AzPhysicalRentDraft(
    amount: double.tryParse(v.text('physicalAmount').trim()) ?? 0,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
        _dateRaw(v.raw('physicalDate'), todayMs)),
    accountId: raw is int ? raw : 0,
    period: rentPeriodText(start, end),
    note: v.text('physicalNote').trim(),
  );
}

/// 起止日 → 期间文本，唯一真源：弹层预览与写库 period 列都调它。
/// 天数含首尾（1 月 1 日到 1 月 1 日算 1 天），与「收了多久租金」的直觉一致。
String rentPeriodText(int startMs, int endMs) {
  final DateTime start = DateTime.fromMillisecondsSinceEpoch(startMs);
  final DateTime end = DateTime.fromMillisecondsSinceEpoch(endMs);
  final int days = DateTime(end.year, end.month, end.day)
          .difference(DateTime(start.year, start.month, start.day))
          .inDays +
      1;
  return '${_ymd(start)} ~ ${_ymd(end)}（共 $days 天）';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

int _dateRaw(Object? value, int fallback) =>
    value is int ? value : fallback;

/// 动态提示行：随起止日实时给出期间与天数，截止早于起始时给出警示。
Widget _rentPeriodCaption(SheetFormValues v, int todayMs) {
  final int start = _dateRaw(v.raw('physicalStartDate'), todayMs);
  final int end = _dateRaw(v.raw('physicalEndDate'), todayMs);
  if (end < start) {
    return const SheetCaption(
      text: '出租截止日不能早于起始日',
      align: TextAlign.start,
    );
  }
  return SheetCaption(
    text: '本次登记覆盖：${rentPeriodText(start, end)}；'
        '按实际收到的租金登记，不自动排期、不处理中途退租',
    align: TextAlign.start,
  );
}
