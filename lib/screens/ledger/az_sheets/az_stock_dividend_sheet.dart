part of '../az_sheets.dart';

/// A4 股票分红的输入：每 10 股方案 + 分红日 + 到账投资账户。
/// 【所属模块】screens/ledger · 股票分红弹层
/// 【实现功能】承载用户填的「每 10 股派多少（含税）/ 转多少 / 送多少」、分红日与到账账户；计算结果由服务按唯一真源算定，不进结果类。
/// 【使用限制】不可变；不写库；三项至少一项 > 0 由 onSubmit 校验；到投资账户金额与摊薄成本价由 `AzStockDividendFacts.breakdown` 算，弹层只展示。
/// 【入参与结果】构造收各字段；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzStockDividendDraft {
  const AzStockDividendDraft({
    required this.cashPer10,
    required this.transferPer10,
    required this.bonusPer10,
    required this.accountId,
    required this.occurredAt,
  });

  final double cashPer10;
  final double transferPer10;
  final double bonusPer10;
  final int accountId;
  final DateTime occurredAt;
}

/// A4「登记分红」：按 A 股真实方案口径，每 10 股填派息 / 转增 / 送股。
///
/// 与「再次买入」「卖出」并列，一个形态一个组件；软件不联网取分红方案，
/// 用户按公告填三项，下方构成行实时给出：税前派息 = 到账投资账户 + 红利税、
/// 送转新增股数、分红后持股数与摊薄成本价（唯一真源 `dividendOf`）。
/// 【所属模块】screens/ledger · 股票分红弹层
/// 【实现功能】收每 10 股派息(含税)/转增/送股、分红日与到账投资账户；动态行按当前输入实时重算分红结果并展示口径说明；取消返回 null。
/// 【使用限制】不自己拼分红公式，只经 `AzStockDividendFacts.breakdown` 委托唯一真源；账户候选只给 K4 投资账户；不写库、不判断券商补缴税时点。
/// 【入参与结果】收 context / 持仓事实 / 默认到账账户 id；返回 `Future<AzStockDividendDraft?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】三项全 0、负数、账户未选抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzStockDividendDraft?> showAzStockDividendSheet(
  BuildContext context, {
  required AzStockDividendFacts facts,
  int defaultAccountId = 0,
}) async {
  final int todayMs = DateTime.now().millisecondsSinceEpoch;
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'investment')
      .toList(growable: false);
  final FormSheetDynamicController controller = FormSheetDynamicController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '登记分红',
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
          afterKey: 'dividendBonusPer10',
          builder: (SheetFormValues v) => _stockDividendBreakdown(v, facts),
        ),
      ],
      items: <SheetFormItem>[
        const SheetFormNoteItem(
          key: 'dividendCaption',
          text: '按公告的「每 10 股」填：10 派 X 元（含税）/ 10 转 Y 股 / '
              '10 送 Z 股；软件按你的持仓与买入批次算本次结果',
          align: TextAlign.start,
        ),
        const SheetFormSingleLineTextItem(
          key: 'dividendCashPer10',
          label: '派多少元（含税）',
          isRequired: true,
          initialValue: '0',
          hint: '0.00',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _dividendPer10Validator,
        ),
        const SheetFormSingleLineTextItem(
          key: 'dividendTransferPer10',
          label: '转增多少股',
          isRequired: true,
          initialValue: '0',
          hint: '0',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _dividendPer10Validator,
        ),
        const SheetFormSingleLineTextItem(
          key: 'dividendBonusPer10',
          label: '送多少股',
          isRequired: true,
          initialValue: '0',
          hint: '0',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _dividendPer10Validator,
        ),
        SheetFormCustomItem(
          key: 'dividendDate',
          label: '分红到账日',
          isRequired: true,
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        SheetFormCustomItem(
          key: 'dividendAccountId',
          label: '到账投资账户',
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
        final double cash = _per10(values, 'dividendCashPer10');
        final double transfer = _per10(values, 'dividendTransferPer10');
        final double bonus = _per10(values, 'dividendBonusPer10');
        if (cash == 0 && transfer == 0 && bonus == 0) {
          throw ArgumentError('请填写每 10 股派息 / 转增 / 送股至少一项');
        }
        if (values.raw('dividendAccountId') is! int) {
          throw ArgumentError('请选择到账投资账户');
        }
      },
    ),
  );
  if (v == null || !context.mounted) return null;
  final Object? raw = v.raw('dividendAccountId');
  final Object? dateRaw = v.raw('dividendDate');
  return AzStockDividendDraft(
    cashPer10: _per10(v, 'dividendCashPer10'),
    transferPer10: _per10(v, 'dividendTransferPer10'),
    bonusPer10: _per10(v, 'dividendBonusPer10'),
    accountId: raw is int ? raw : 0,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
        dateRaw is int ? dateRaw : todayMs),
  );
}

String? _dividendPer10Validator(String v) {
  final String t = v.trim();
  if (t.isEmpty) return '请填 0 或正数';
  final double? d = double.tryParse(t);
  if (d == null || d < 0) return '请填不小于 0 的数';
  return null;
}

double _per10(SheetFormValues v, String key) =>
    double.tryParse(v.text(key).trim()) ?? 0;

/// 实时构成行：税前派息 = 到账投资账户 + 红利税，并给送转与成本价口径。
/// 与贷款·提前还款、分期·提前还清的构成行同形态（同一个 SheetBreakdownRow）。
/// 【实现功能】按当前三项输入与持仓事实重算结果，纯展示、不写值、不调服务。
/// 【异常与调用方处理】解析失败按 0 处理；不抛异常。
Widget _stockDividendBreakdown(
  SheetFormValues v,
  AzStockDividendFacts facts,
) {
  // 分红日与写库时服务收到的 occurredAt 同源：红利税分档按各批次
  // 到这一天的持股时长算，弹层看到什么、落库就是什么。
  final Object? dateRaw = v.raw('dividendDate');
  final AzStockDividendResult r = facts.breakdown(
    cashPer10: _per10(v, 'dividendCashPer10'),
    transferPer10: _per10(v, 'dividendTransferPer10'),
    bonusPer10: _per10(v, 'dividendBonusPer10'),
    at: dateRaw is int
        ? DateTime.fromMillisecondsSinceEpoch(dateRaw)
        : DateTime.now(),
  );
  final String holding = '送转新增 '
      '${r.sharesAdded.toStringAsFixed(0)} 股 → 分红后 '
      '${r.sharesAfter.toStringAsFixed(0)} 股，'
      '成本价 ${r.costPriceAfter.toStringAsFixed(2)} 元（总成本不变）';
  if (r.grossCash <= 0) {
    return SheetCaption(
      text: '$holding；纯送转无现金到账',
      align: TextAlign.start,
    );
  }
  return SheetBreakdownRow(
    totalLabel: '税前派息',
    total: r.grossCash,
    parts: <SheetBreakdownPart>[
      SheetBreakdownPart('到账投资账户', r.netCash),
      if (r.tax > 0) SheetBreakdownPart('红利税', r.tax),
    ],
    hint: '$holding；红利税按各买入批次到分红日的持股时长分档'
        '（≤1 个月 20%、≤1 年 10%、>1 年免征）加权预扣，'
        '送股按面值 1 元/股计入税基、转增不计税；以券商账单为准',
    warning: r.tax > 0
        ? '本次预扣红利税 ${r.tax.toStringAsFixed(2)} 元，'
            '实际补缴时点由券商决定，软件只按分红日口径留痕'
        : null,
  );
}
