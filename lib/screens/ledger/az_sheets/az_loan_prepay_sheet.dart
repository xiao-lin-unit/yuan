part of '../az_sheets.dart';

/// 贷款·提前还款 的弹层结果：只承载这一形态需要的五个值。
/// 【所属模块】screens/ledger · 还款弹层（贷款·提前还款）
/// 【实现功能】把实还额、付款账户、是否先还本期、违约金开关与用户填的违约金金额交给详情页。
/// 【使用限制】不可变；金额单位元；penaltyOverride 只在 hasPenalty 为 true 时有值，留空按 0；不含结清规则等分期字段。
/// 【入参与结果】构造收 amount / repayAccountId / payCurrentTerm / hasPenalty / penaltyOverride；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方须判 mounted 与账户为空。
class LoanPrepayResult {
  const LoanPrepayResult({
    required this.amount,
    required this.repayAccountId,
    required this.payCurrentTerm,
    required this.hasPenalty,
    this.penaltyOverride,
  });

  final double amount;
  final int? repayAccountId;
  final bool payCurrentTerm;
  final bool hasPenalty;

  /// 用户按合同填的提前还款违约金；null 表示不收违约金，留空按 0。
  final double? penaltyOverride;
}

/// 贷款·提前还款（含「无自动计划时登记还款」），直达 IF-Z17。
///
/// 与另外三个还款弹层是并列关系，不共享形态标记：本文件不存在
/// 不含任何形态标记字段。实时构成行、违约金参考值、差额软校验
/// 等业务口径都只属于这一形态。
/// 要改提前还款的提示，只看这一个文件。
/// 【所属模块】screens/ledger · 还款弹层（贷款·提前还款）
/// 【实现功能】带出当期应还额作默认金额；展开「先还本期 / 是否有违约金 / 违约金金额」动作输入；实还金额下方给实时构成行，违约金输入框下方给「本次可能要缴纳的违约金」参考值（ⓘ 只说「已含在本次实还中」），差额超限时一次确认后可照常放行；输入默认 0、留空也按 0，取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该不该收违约金；违约金参考值只由本次实还（扣本期后）与登记费率反推、**仅供用户填金额时参考，既不参与扣除推导也不作为写库默认值**；实际还本金 = 实还 [− 本期] − 实际违约金；hasCurrentPlan 是「这笔债当前有没有待还计划」的业务事实，为 false 时不给「先还本期」开关；复用的全是抽象公共组件（AppSheetShell / FormSheetDynamicContent / SheetFormItem / SheetBreakdownRow / SheetCaption / AzAccountField），不提取业务复用层。
/// 【入参与结果】收 context / 名称 / 建议金额 / hasCurrentPlan / 违约金参考费率 / 可选标题 / 主表已绑定账户 id；返回 `Future<LoanPrepayResult?>`，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<LoanPrepayResult?> showLoanPrepaySheet(
  BuildContext context, {
  required String name,
  required double suggestedAmount,
  required bool hasCurrentPlan,
  double penaltyRate = 0,
  String? title,
  int defaultAccountId = 0,
}) async {
  // 新增负债时 link_account_id 是可选技术列，用户几乎不会填；若还款时只回落
  // 主表，resolveRepayAccountIn 会抛错、整笔还款 100% 失败。这里直接从账户
  // 账本给出可选账户，信用卡不作为贷款扣款账户（IF-Z23）。
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null && !a.archived && a.kind != AccountKind.credit)
      .toList(growable: false);
  final FormSheetDynamicController controller = FormSheetDynamicController();
  final SheetFormValues? values = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: title ?? '提前还款',
      subtitle: name,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还款',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetDynamicContent(
      controller: controller,
      // 条件显隐与值收集共用一份判据：关掉「是否有违约金」时，违约金金额
      // 这项连草稿都不写，杜绝切回时带出上次填过的旧值。
      hiddenKeys: (SheetFormValues v) => <String>{
        if (!v.flag('hasPenalty')) 'penaltyAmount',
      },
      // 两处提示各管一件事，位置跟着被解释的字段走：
      // · 实还金额下方：构成行（可核对的数字，代替「注意违约金已包含」这类警告）
      // · 违约金输入框下方：本次可能要缴纳的违约金参考值（填金额时就在视野里）
      dynamicRows: <SheetFormDynamicRow>[
        SheetFormDynamicRow(
          afterKey: 'amount',
          builder: (SheetFormValues v) =>
              _repayBreakdown(v, suggestedAmount: suggestedAmount),
        ),
        SheetFormDynamicRow(
          afterKey: 'penaltyAmount',
          builder: (SheetFormValues v) => _penaltyReference(
            v,
            suggestedAmount: suggestedAmount,
            penaltyRate: penaltyRate,
          ),
        ),
      ],
      items: <SheetFormItem>[
        SheetFormCustomItem(
          key: 'repayAccountId',
          label: '付款账户',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId,
            onChanged: onChanged,
            allowEmpty: false,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '本次实还金额',
          isRequired: true,
          initialValue: suggestedAmount.toStringAsFixed(2),
          hint: '0.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          showClearButton: true,
          validator: (String v) {
            final double? d = double.tryParse(v.trim());
            if (d == null || d <= 0) return '请填大于 0 的金额';
            return null;
          },
        ),
        // 无自动计划（一次性 / 随借随还）时本质是主动登记还款，
        // 没有「本期」可先还，不给这个开关。
        if (hasCurrentPlan)
          const SheetFormToggleItem(
            key: 'payCurrent',
            label: '先还本期',
            initialValue: true,
            dividerAbove: true,
          ),
        const SheetFormToggleItem(
          key: 'hasPenalty',
          label: '是否有违约金',
          initialValue: false,
          dividerAbove: true,
          infoMessage: '这笔违约金已含在「本次实还金额」里，不会另外从账户扣一次。',
        ),
        SheetFormSingleLineTextItem(
          key: 'penaltyAmount',
          label: '违约金（已含在本次实还中）',
          initialValue: '0',
          hint: '默认 0，可按合同修改',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          showClearButton: true,
          validator: _penaltyValidator,
        ),
      ],
    ),
  );
  if (values == null || !context.mounted) return null;
  final double amount = double.tryParse(values.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  final bool hasPenalty = values.flag('hasPenalty');
  // 输入默认 0，留空也按 0：参考值只是给用户看的数，不落到 penaltyOverride。
  final double? penaltyOverride = hasPenalty
      ? (double.tryParse(values.text('penaltyAmount').trim()) ?? 0)
      : null;
  final LoanPrepayResult result = LoanPrepayResult(
    amount: amount,
    repayAccountId: repayAccountId,
    payCurrentTerm: hasCurrentPlan && values.flag('payCurrent'),
    hasPenalty: hasPenalty,
    penaltyOverride: penaltyOverride,
  );
  // 软校验：本期 + 违约金已超出实还，说明用户很可能把违约金当成另外一笔输入。
  // 只提示一次并由用户决定，确认后照常放行 —— 这种填法不污染金额、不破坏
  // 恒等式，硬拦反而让用户记不了账（软件容纳事实、不审判事实）。
  final double currentTotal = result.payCurrentTerm ? suggestedAmount : 0;
  // 只按用户实际填的金额判断；参考值不参与扣除推导，也不当默认值。
  final double penalty = penaltyOverride ?? 0;
  if (penalty > 0 && amount < currentTotal + penalty - 0.005) {
    final double gap = currentTotal + penalty - amount;
    bool confirmed = false;
    await AppSheetShell.show<void>(
      context,
      barrierDismissible: false,
      header: SheetHeader(
        title: '核对本次实还',
        centered: true,
        leading: const SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '本次实还里可能没算上违约金',
        description: '本期应还 ${currentTotal.toStringAsFixed(2)} 元 + '
            '违约金 ${penalty.toStringAsFixed(2)} 元，已比本次实还 '
            '${amount.toStringAsFixed(2)} 元多出 ${gap.toStringAsFixed(2)} 元。'
            '违约金是占用本次实还金额的，不会另外从账户扣款；'
            '按当前填法，本次没有金额用于提前还本金，剩余本金不会下降，'
            '也不会因这笔钱变多，差额全部计入这笔贷款的总亏损。',
        secondaryLabel: '返回修改',
        primaryLabel: '确认按此记录',
        icon: AppIcons.warning,
        intent: SheetIntent.warning,
        onPrimaryAsync: () async {
          confirmed = true;
        },
      ),
    );
    if (!confirmed) return null;
  }
  return result;
}

/// 违约金金额只校验格式与下限，不校验「该不该收」「按什么基数算」。
String? _penaltyValidator(String v) {
  final String t = v.trim();
  if (t.isEmpty) return null; // 留空按 0 记账
  final double? d = double.tryParse(t);
  if (d == null || d < 0) return '请填不小于 0 的金额';
  return null;
}

/// 按本次实还（扣本期后）与登记费率反推「本次可能要缴纳的违约金」参考值。
///
/// A = 实还 − 本期，r = 登记费率，且合同口径 A = P + F、F = P × r，
/// 故 F = r × A / (1 + r)。只依赖 A 与 r，**不含用户已填的违约金**，
/// 也不会拿扣掉违约金后的净额去反推 —— 那会自指循环。
/// 只供 `_penaltyReference` 展示使用：不写库、不进构成行、不进软校验，
/// 绝不作为「实际可用值」或留空默认值（输入默认 0、留空按 0）。
/// 【所属模块】screens/ledger · 还款弹层（贷款·提前还款）
/// 【实现功能】把 A 与费率交给服务层纯函数算参考值，只供参考值行展示。
/// 【使用限制】纯计算；A 夹到 0；不判断免收 / 分档 / 基数。
/// 【入参与结果】收实还 / 本期 / 费率；返回 double 元。
/// 【异常与调用方处理】不抛异常；费率或 A 非正返回 0。
double _repayEstimate(double amount, double current, double rate) =>
    AzLiabilityService.penaltyEstimate(
      amount - current > 0 ? amount - current : 0,
      rate,
    );

/// 实时构成行：把「本次实还 = 本期 + 还本金 + 违约金」摆成可核对的等式。
/// 【所属模块】screens/ledger · 还款弹层（贷款·提前还款）
/// 【实现功能】按当前表单值算本期、还本金、违约金三段，给出口径说明与差额警示；参考值不在这里出现，也不作为违约金拟用值。
/// 【使用限制】纯展示；不写值、不判断规则、不调服务；只属于本形态，不带形态参数；违约金只取用户填的值，留空按 0，不用参考值兜底。
/// 【入参与结果】收当前表单值与建议金额；返回 SheetBreakdownRow。
/// 【异常与调用方处理】解析失败按 0 处理；不抛异常。
Widget _repayBreakdown(
  SheetFormValues v, {
  required double suggestedAmount,
}) {
  final double amount = double.tryParse(v.text('amount').trim()) ?? 0;
  final bool withPenalty = v.flag('hasPenalty');
  final double current = v.flag('payCurrent') ? suggestedAmount : 0;
  final double? typed = withPenalty
      ? double.tryParse(v.text('penaltyAmount').trim())
      : null;
  // 输入默认 0、留空按 0；参考值只显示在违约金输入框下方，不参与扣除推导。
  final double penalty = typed ?? 0;
  // 实际本次还款本金 = 本次还款金额 [− 本期还款额] − 实际违约金额。
  // 不夹取：等式「实还 = 本期 + 违约金 + 还本金」任意时点恒成立，
  // 负数本身就是最直观的「这么填不对」，夹成 0 反而造假等式。
  final double principal = amount - current - penalty;
  final double gap = current + penalty - amount;
  final List<SheetBreakdownPart> parts = <SheetBreakdownPart>[
    if (current > 0) SheetBreakdownPart('本期', current),
    if (penalty > 0) SheetBreakdownPart('违约金', penalty),
    SheetBreakdownPart('还本金', principal),
  ];
  return SheetBreakdownRow(
    totalLabel: '本次实还',
    total: amount,
    parts: parts,
    hint: withPenalty
        ? '实际还本金 = 本次实还 [− 本期] − 实际违约金'
        : '本次实还 = 本期应还 + 本次还本金 + 违约金，三项都从这一笔里扣',
    warning: gap > 0.005
        ? '本期与违约金合计已超出本次实还 ${gap.toStringAsFixed(2)} 元，请核对'
        : null,
  );
}

/// 违约金输入框下方的参考值行：本次可能要缴纳的违约金，供用户填金额时对照。
/// 【所属模块】screens/ledger · 还款弹层（贷款·提前还款）
/// 【实现功能】显示按 `r×A/(1+r)` 反推的参考值，明确说明仅供参考、输入默认 0 且留空按 0。
/// 【使用限制】纯展示；只在勾了「是否有违约金」时随输入框一起出现；不写值、不判断规则、不作为写库默认值或实际可用值。
/// 【入参与结果】收当前表单值与建议金额 / 登记费率；返回 SheetCaption。
/// 【异常与调用方处理】解析失败按 0 处理；不抛异常；调用方不得把本行数值写进任何计算结果。
Widget _penaltyReference(
  SheetFormValues v, {
  required double suggestedAmount,
  required double penaltyRate,
}) {
  final double amount = double.tryParse(v.text('amount').trim()) ?? 0;
  final double current = v.flag('payCurrent') ? suggestedAmount : 0;
  final double estimate = _repayEstimate(amount, current, penaltyRate);
  final String text = penaltyRate > 0
      ? '参考值 ${estimate.toStringAsFixed(2)} 元，仅供参考；默认 0，可按合同修改。'
      : '未登记违约金率，默认按 0 记账。';
  return SheetCaption(text: text, align: TextAlign.start);
}
