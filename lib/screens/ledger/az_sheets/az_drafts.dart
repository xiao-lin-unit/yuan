part of '../az_sheets.dart';
class AzEntryDraft {
  const AzEntryDraft({
    required this.mainValues,
    required this.subValues,
    this.debitFromAccount = false,
  });

  final Map<String, Object?> mainValues;
  final Map<String, Object?> subValues;

  /// 本次新增是否从主表绑定的投资账户扣款；只在新建时有意义，编辑恒 false。
  /// 【所属模块】screens/ledger · 新增表单
  /// 【实现功能】把「是否扣款」动作开关从表单带到 AzWriteController.createEntry，不写进任何表。
  /// 【使用限制】纯动作标志；为 true 时必须同时给出可用的绑定账户，否则写入口抛错整体回滚。
  /// 【入参与结果】构造默认 false；消费方只读。
  /// 【异常与调用方处理】不抛异常；合法性由表单 onSubmit 与写入口双重校验。
  final bool debitFromAccount;
}

/// 一次还款动作的用户输入（只装动作，金额拆分与罚费由软件算）。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】承载实还金额与「是否提前还款 / 是否还本期 / 是否有违约金 / 结清规则」等动作开关，以及用户按合同填的违约金金额。
/// 【使用限制】不可变；金额单位元；penaltyOverride 只是占用本次实还金额的一段标注，不产生第二条账户流水；settleRule 用草案的英文 code；软件不判断用户是否一次性还清。
/// 【入参与结果】构造收各动作字段；消费方只读字段并交给 AzRepaymentService。
/// 【异常与调用方处理】不抛异常；非法组合由负债服务在事务内校验并上抛。
class AzRepaySheetResult {
  const AzRepaySheetResult({
    required this.amount,
    required this.prepay,
    required this.payCurrentTerm,
    required this.hasPenalty,
    required this.settleAll,
    required this.partialMode,
    required this.repayAccountId,
    this.penaltyOverride,
    this.settleRule,
    this.ruleRatio,
    this.serviceFee,
  });

  final double amount;
  /// 付款账户 id；由弹层下拉给出，交给 AzRepaymentService 写账户出账。
  final int? repayAccountId;
  final bool prepay;
  final bool payCurrentTerm;
  final bool hasPenalty;

  /// 用户按合同填的提前还款违约金；null 表示由服务按费率带出默认值。
  /// 【所属模块】screens/ledger · 还款弹层
  /// 【实现功能】把「是否有违约金」旁填的金额透传到 AzPrepayRequest.penaltyOverride。
  /// 【使用限制】只在 hasPenalty 为 true 时有值；不判断计费基数、年限分档与免收条件；金额已含在 amount 里。
  /// 【入参与结果】构造可空；消费方只读。
  /// 【异常与调用方处理】不抛异常；越界由 AzLiabilityService 在事务内拒绝并回滚。
  final double? penaltyOverride;
  final bool settleAll;
  final String partialMode;
  final String? settleRule;
  final double? ruleRatio;
  final double? serviceFee;
}

/// 枚举值 → 中文显示（还款弹层的结清规则下拉用）。
const Map<String, String> _kEnumLabels = <String, String>{
  'waive_unbilled': '免收未出账手续费',
  'charge_all_remaining': '收齐剩余各期手续费',
  'charge_one_more': '只加收一期手续费',
  'ratio_of_remaining': '按剩余本金比例收',
  'extra_service_fee': '另收一笔服务费',
};

/// 分期提前结清规则（与 AzSchema.tableColumns 的 options 完全一致）。
const List<String> _kSettleRules = <String>[
  'waive_unbilled',
  'charge_all_remaining',
  'charge_one_more',
  'ratio_of_remaining',
  'extra_service_fee',
];

/// ⑤ 新增第一步：按类型组选类型。与账户页 `showAccountKindPicker` 同构。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】弹出按 AzSchema.groups 顺序排好的类型选择表，取消返回 null，选中返回 AzTypeSpec。
/// 【使用限制】side 只能是 'asset' / 'liability'；页面拿到 null 时不得继续新增流程。
/// 【入参与结果】收 context 与 side；返回 Future<AzTypeSpec?>，调用方必须 await 并判 mounted。
/// 【异常与调用方处理】不抛异常；弹层被系统关闭返回 null；调用方需自行判空、判 mounted。
class AzStockActionDraft {
  const AzStockActionDraft({
    required this.price,
    required this.quantity,
    required this.fee,
    this.debit = true,
    this.accountId,
  });

  final double price;
  final double quantity;
  final double fee;
  final bool debit;
  final int? accountId;
}

const String _kStockPriceKey = 'price';
const String _kStockQtyKey = 'quantity';
const String _kStockFeeKey = 'fee';
const String _kStockDebitKey = 'debit';
const String _kStockAccountKey = 'accountId';

/// 通用股票动作弹层：字段由调用方给，值收集、校验、防连点与关闭统一走 FormSheetContent。
class AzLoanRepayDraft {
  const AzLoanRepayDraft({
    required this.amount,
    required this.method,
    required this.repaidAt,
    required this.note,
  });

  final double amount;
  final AzLoanRepayMethod method;
  final DateTime repaidAt;
  final String note;
}

/// 登记一次收回：方式、金额、日期、备注（次要内容排最后）。
/// 【所属模块】screens/ledger · A3 收回弹层
/// 【实现功能】收集「还本金 / 还本息」与本次实收金额；还本息由服务先清往期月息、剩余再冲本金。
/// 【使用限制】不写库；金额上限由 AzAssetLoanService 在事务内校验并回滚。
/// 【入参与结果】收 context / 待还本金 / 未付利息（用于金额标签）；取消返回 null。
/// 【异常与调用方处理】写库异常由 AzAssetLoanService 上抛，本弹层只做金额校验。
class AzFundBuyDraft {
  const AzFundBuyDraft({
    required this.nav,
    required this.amount,
    required this.feeRate,
    required this.debit,
    required this.accountId,
  });

  final double nav;
  final double amount;
  final double feeRate;
  final bool debit;
  final int? accountId;
}

const String _kFundNavKey = 'nav';
const String _kFundAmountKey = 'amount';
const String _kFundRateKey = 'rate';
const String _kFundAccountKey = 'accountId';
const String _kFundDebitKey = 'debit';

/// 基金再次买入：净值、金额、费率、扣款账户与「是否扣款」开关。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】收集一次申购参数；默认扣款，关掉则只补登历史买入批次。
/// 【使用限制】账户候选只给流动资金账户；不写库。
/// 【入参与结果】收 context / 默认账户 id；取消返回 null。
/// 【异常与调用方处理】写库异常由 AzFundTradeService 上抛，本弹层只做字段校验。
class AzFundSellDraft {
  const AzFundSellDraft({
    required this.nav,
    required this.quantity,
    required this.fee,
    required this.accountId,
    this.allowLocked = false,
  });

  final double nav;
  final double quantity;
  final double fee;
  final int accountId;

  /// 用户已在封闭期确认弹层里明确选择继续卖出；服务据此允许消耗未解锁批次。
  /// 【所属模块】screens/ledger · 基金交易弹层
  /// 【实现功能】把「确认继续」这一用户决定带进唯一卖出接口，页面不自行放宽校验。
  /// 【使用限制】为 true 时卖出数量必然超过已解锁份额；取消确认时弹层返回 null，不产生本对象。
  /// 【入参与结果】构造默认 false；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool allowLocked;
}

const String _kFundSellNavKey = 'sellNav';
const String _kFundSellQtyKey = 'sellQuantity';
const String _kFundSellFeeKey = 'redemptionFee';
const String _kFundSellAccountKey = 'creditAccountId';

/// 基金卖出：净值、份额、赎回费、到账账户；涉及封闭期份额时先确认再放行。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】收集一次赎回参数；卖出数量超过已解锁份额时弹确认框，取消即放弃、确认才允许服务消耗未解锁批次。
/// 【使用限制】账户候选只给流动资金账户；totalQuantity / sellable / locked / nextUnlockAt 由详情页从共享账本算出；不写库。
/// 【入参与结果】收 context / 默认账户 / 持有份额 / 已解锁份额 / 锁定份额 / 最近解锁日；取消或确认框取消都返回 null。
/// 【异常与调用方处理】超出持有份额、账户未选、净额 <= 0 均抛 ArgumentError 保留弹窗；写库异常由服务上抛。