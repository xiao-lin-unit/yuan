import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/utils/money.dart';

/// 本文件私有：取查询结果首行，避免引入 package:collection 依赖。
/// 【所属模块】service/ledger · 内部工具
/// 【实现功能】为空列表返回 null、非空返回首元素。
/// 【使用限制】只在本文件内使用，不与全库其它扩展同名冲突。
/// 【入参与结果】无入参；返回 T?。
/// 【异常与调用方处理】不抛异常；调用方判空后再读字段。
extension _AzFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final Iterator<T> it = iterator;
    return it.moveNext() ? it.current : null;
  }
}

/// 一次还款动作在债务侧算出来的结果，供跨模块编排服务写账户流水。
/// 【所属模块】service/ledger · 还款结果契约
/// 【实现功能】承载实还金额、还款账户、挂载信用卡、是否结清与下一条待还 id；账户侧只按本结果写流水，不再读债务表。
/// 【使用限制】不可变；金额单位为元；mountCreditcardId 为 null 表示不挂卡、不写第二条入账腿；nextPendingId 为 null 表示已结清。
/// 【入参与结果】构造收 repayId / amount / repayAccountId / mountCreditcardId / settled / nextPendingId；消费方只读字段。
/// 【异常与调用方处理】不抛异常；调用方须先判 settled / repayAccountId 是否为有效账户再写出账流水。
class AzRepayOutcome {
  const AzRepayOutcome({
    required this.repayId,
    required this.amount,
    required this.repayAccountId,
    required this.mountCreditcardId,
    required this.settled,
    required this.nextPendingId,
  });

  final int repayId;
  final double amount;
  final int repayAccountId;
  final int? mountCreditcardId;
  final bool settled;
  final int? nextPendingId;
}

/// 撤回最后一次还款在债务侧算出来的结果，供跨模块编排服务写账户冲正流水。
/// 【所属模块】service/ledger · 还款撤回结果契约
/// 【实现功能】承载被撤回记录的实还金额与还款账户、回溯后的剩余本金与恢复的待还计划 id；账户侧只按本结果写一条反向入账，不再读债务表。
/// 【使用限制】不可变；金额单位为元；restoredPlanId 为 null 表示「提前还款不还本期」形态，只重算当期 pending、不新建计划。
/// 【入参与结果】构造收 repayId / amount / repayAccountId / restoredRemaining / restoredPlanId；消费方只读字段。
/// 【异常与调用方处理】不抛异常；调用方须先判 repayAccountId 与 amount 有效再写冲正流水。
class AzWithdrawOutcome {
  const AzWithdrawOutcome({
    required this.repayId,
    required this.amount,
    required this.repayAccountId,
    required this.restoredRemaining,
    required this.restoredPlanId,
  });

  final int repayId;
  final double amount;
  final int repayAccountId;
  final double restoredRemaining;
  final int? restoredPlanId;
}

/// 负债模块功能接口收口（对应《资产表结构草案.md》8.4 IF-Z13~IF-Z23）。
///
/// 所有公开方法第一参数一律收 [DatabaseExecutor]，**不自建事务、不刷新快照**，
/// 由 [AzRepaymentService] / [AzWriteController] 放进 UnitOfWork.run 编排；
/// 账户出账只由 AccountLedger 写，本类不碰 accounts 与 account_entries。
/// 【所属模块】service/ledger · 负债功能
/// 【实现功能】新建首条待还、逐期生成下一条、执行一期还款、提前还款、分期结清、随借随还支取、撤回最后一次还款、逾期扫描、总亏损累加、抵押状态同步、还款账户回落。
/// 【使用限制】必须在 UnitOfWork.run 事务内调用；金额列一律 TEXT 十进制字符串写回，计算中间量用 double 向下取整到分，**写库与累加一律走 Money 的整数分 / 十进制字面量**；禁止定时生成、禁止一次排满全部期数、禁止预填 remaining_after；软件不判断「该不该收违约金」与「是不是一次性还清」。
/// 【入参与结果】构造收 AzDao；各方法收 txn 与业务参数，返回记录 id / 状态字符串 / AzRepayOutcome，必须 await；结果只用于对账与展示，不得写回 accounts.balance。
/// 【异常与调用方处理】ArgumentError（金额非法、枚举非法、抵押缺资产、规则输入缺失、金额不是整期额）、StateError（无 pending、已结清、非 revolving、账户无效、无可撤回还款）、DAO/CHECK 异常原样上抛由外层事务整体回滚；调用方自行 try/catch 提示用户并保持旧快照。
/// 分期提前还清的金额构成：弹层构成行与写库共用的唯一真源（统-18）。
/// 【所属模块】service/ledger · 分期结清
/// 【实现功能】把「本次实还 = 剩余本金 + 本期利息 + 本期手续费 + 剩余手续费 + 额外费用」拆成五段，供展示与落库同用。
/// 【使用限制】不可变；金额单位元；各段非负；`total` 为五段之和，调用方不得另拼一套相加。
/// 【入参与结果】构造收五段与合计；消费方只读。
/// 【异常与调用方处理】不抛异常；只由 `AzSettleFacts.breakdown` 产出。
class AzSettleBreakdown {
  const AzSettleBreakdown({
    required this.remainingPrincipal,
    required this.perTermInterest,
    required this.perTermFee,
    required this.remainingFee,
    required this.extraFee,
    required this.total,
  });

  final double remainingPrincipal;
  final double perTermInterest;
  final double perTermFee;
  final double remainingFee;
  final double extraFee;
  final double total;
}

/// 分期提前还清时所需的次表事实（只读快照，不含任何规则判断）。
/// 【所属模块】service/ledger · 分期结清
/// 【实现功能】把次表六列带到弹层，由 `breakdown` 委托唯一真源算金额构成。
/// 【使用限制】不可变；费率一律小数（与落库 REAL 一致）；弹层不另算公式；`installmentAmount` 是等本等费的固定计费基数，不是剩余本金。
/// 【入参与结果】构造收分期总额 / 剩余本金 / 已还期数 / 总期数 / 年利率 / 每期手续费率；`breakdown` 返回 `AzSettleBreakdown`。
/// 【异常与调用方处理】不抛异常；规则合法性由 `settleInstallmentIn` 校验。
class AzSettleFacts {
  const AzSettleFacts({
    required this.installmentAmount,
    required this.remainingPrincipal,
    required this.paidTerms,
    required this.totalTerms,
    required this.annualRate,
    required this.perTermFeeRate,
  });

  /// 分期总额（订单 / 账单金额），等本等费下每期息费的唯一计费基数。
  final double installmentAmount;
  final double remainingPrincipal;
  final int paidTerms;
  final int totalTerms;
  final double annualRate;
  final double perTermFeeRate;

  /// 弹层构成行与写库都走这里，避免「展示一个数、落库另一个数」。
  AzSettleBreakdown breakdown({
    required String rule,
    double? ratio,
    double? serviceFee,
  }) =>
      AzLiabilityService.settleBreakdownOf(
        installmentAmount: installmentAmount,
        remainingPrincipal: remainingPrincipal,
        paidTerms: paidTerms,
        totalTerms: totalTerms,
        annualRate: annualRate,
        perTermFeeRate: perTermFeeRate,
        rule: rule,
        ratio: ratio,
        serviceFee: serviceFee,
      );
}

class AzLiabilityService {
  const AzLiabilityService(this.dao);

  final AzDao dao;

  static const String _loanSub = 'az_liability_loan';
  static const String _loanRepay = 'az_liability_loan_repay';
  static const String _loanDraw = 'az_liability_loan_draw';
  static const String _instSub = 'az_liability_installment';
  static const String _instRepay = 'az_liability_installment_repay';
  static const String _main = 'az_liabilities';

  static const List<String> _loanMethods = <String>[
    'equal_principal',
    'equal_installment',
    'interest_first',
    'lump_sum',
    'revolving',
  ];

  /// 与 AzSchema.tableColumns 中 settle_rule 的 options 完全一致（英文 code）。
  static const List<String> _settleRules = <String>[
    'waive_unbilled',
    'charge_all_remaining',
    'charge_one_more',
    'ratio_of_remaining',
    'extra_service_fee',
  ];

  /// 【所属模块】service/ledger · 负债功能
  /// 【实现功能】校验贷款新增录入：还款方式封闭枚举、抵押必选、按期类必填期数与起始日、一次性类必填到期日、期初快照三列合法性；并算出禁用填写的实收金额、end_date 与运行态起点。
  /// 【使用限制】写库前调用；不写库；service_fee 缺省按 0；loan_amount 必须 > 0；end_date 由起始日 + 总期 × 单位推出并存入；期初快照只在新增落库、写后只读。
  /// 【入参与结果】收主表字段与贷款次表字段；返回补好计算列的两份新 Map（不修改入参）。
  /// 【异常与调用方处理】非法枚举 / 金额 / 缺必填抛 ArgumentError；调用方须在事务内使用返回值，不得吞异常后继续写库。
  Map<String, Object?> normalizeLoan(
    Map<String, Object?> mainValues,
    Map<String, Object?> subValues,
  ) {
    final String method = (subValues['repay_method'] ?? '').toString();
    if (!_loanMethods.contains(method)) {
      throw ArgumentError('还款方式只能是五种枚举之一：$method');
    }
    final double loan = _num(subValues['loan_amount']);
    if (loan <= 0) throw ArgumentError('贷款金额必须大于 0');
    final double fee = _num(subValues['service_fee']);
    if (fee < 0) throw ArgumentError('服务费不能为负');
    if (fee > loan) throw ArgumentError('服务费不能超过贷款金额');

    final int hasCollateral = _int(subValues['has_collateral']);
    final int linkAssetId =
        hasCollateral == 1 ? _int(subValues['link_asset_id']) : 0;
    if (hasCollateral == 1 && linkAssetId <= 0) {
      throw ArgumentError('选择有抵押时必须指定抵押资产');
    }

    final bool installmentLike = method != 'lump_sum' && method != 'revolving';
    final int start = _int(mainValues['start_date']);
    if (start <= 0) throw ArgumentError('开始时间必填');
    final int terms = _int(subValues['total_terms']);
    if (installmentLike && terms <= 0) throw ArgumentError('按期还款必须填总期数');

    // 期初快照三件套：上线时已经还过多少。只校验、只在新增时落库，
    // 不补登历史流水（运行模型硬-2 禁止一次排满全部期数）。
    final int openingTerms = _int(subValues['opening_paid_terms']);
    final double openingRepaidTotal = _num(subValues['opening_repaid_total']);
    final double openingRepaidPrincipal =
        _num(subValues['opening_repaid_principal']);
    if (openingTerms < 0) throw ArgumentError('上线前已还期数不能为负');
    if (installmentLike && openingTerms >= terms) {
      throw ArgumentError('上线前已还期数必须小于总期数');
    }
    if (openingRepaidPrincipal < 0 || openingRepaidPrincipal > loan) {
      throw ArgumentError('上线前已还本金必须在 0 与合同本金之间');
    }
    if (openingRepaidTotal < openingRepaidPrincipal) {
      throw ArgumentError('上线前已还总额不能小于已还本金');
    }

    final String unit = (subValues['term_unit'] ?? 'month').toString();
    if (!const <String>['day', 'week', 'month', 'quarter', 'year']
        .contains(unit)) {
      throw ArgumentError('期数单位只能是 day/week/month/quarter/year');
    }

    final Map<String, Object?> main = <String, Object?>{...mainValues};
    final Map<String, Object?> sub = <String, Object?>{
      ...subValues,
      'service_fee': _s(fee),
      // 实际到账禁用填写，一律由减法算出。
      'actual_received_amount': _s(loan - fee),
      // DDL 无默认值且 NOT NULL：初始剩余本金由软件按合同本金推出，表单不填。
      'opening_paid_terms': openingTerms,
      'opening_repaid_total': _s(openingRepaidTotal),
      'opening_repaid_principal': _s(openingRepaidPrincipal),
      // 运行态起点由期初快照推出，后续仍由 markPlanPaidIn 逐期累加；
      // opening_* 三列写后只读，不与累计列形成双真源。
      'remaining_principal': _s(loan - openingRepaidPrincipal),
      'paid_terms': openingTerms,
      'overdue_penalty_rate': _rate(subValues['overdue_penalty_rate']),
      'prepay_penalty_rate': _rate(subValues['prepay_penalty_rate']),
      'annual_rate': _rate(subValues['annual_rate']),
      // 表单隐藏该字段后可能仍带出缓存值，这里在写库前最后一次收口：
      // 「否」一律写 NULL（不指定），绝不留下上一次选过的房产 / 车辆。
      'link_asset_id': hasCollateral == 1 ? linkAssetId : null,
    };
    if (!installmentLike) {
      final int end = _int(mainValues['end_date']);
      if (end <= 0) throw ArgumentError('一次性还清 / 随借随还必须填结束时间');
      sub['total_terms'] = null;
      sub['term_unit'] = null;
      sub['repay_day'] = null;
    } else {
      final DateTime startAt =
          DateTime.fromMillisecondsSinceEpoch(start);
      main['end_date'] = _lastDue(startAt, unit, terms,
              _int(subValues['repay_day']))
          .millisecondsSinceEpoch;
    }
    return <String, Object?>{'main': main, 'sub': sub};
  }

  /// 【所属模块】service/ledger · 负债功能
  /// 【实现功能】校验分期新增录入：总额 > 0、期数 1..60、恒按月、费率与利率非负；算出 end_date 与首期还款日。
  /// 【使用限制】挂卡校验由账户侧在写负债前完成，本方法不读 accounts；不写库。
  /// 【入参与结果】收主表字段与分期次表字段；返回补好计算列的两份新 Map。
  /// 【异常与调用方处理】金额 / 期数 / 率非法抛 ArgumentError；调用方须在事务内使用返回值。
  Map<String, Object?> normalizeInstallment(
    Map<String, Object?> mainValues,
    Map<String, Object?> subValues,
  ) {
    final double amount = _num(subValues['installment_amount']);
    if (amount <= 0) throw ArgumentError('分期总额必须大于 0');
    final int terms = _int(subValues['total_terms']);
    if (terms <= 0 || terms > 60) {
      throw ArgumentError('分期总期数必须在 1~60 之间');
    }
    final int start = _int(mainValues['start_date']);
    if (start <= 0) throw ArgumentError('开始时间必填');
    final double annual = _rate(subValues['annual_rate']);
    final double feeRate = _rate(subValues['per_term_fee_rate']);
    final DateTime startAt = DateTime.fromMillisecondsSinceEpoch(start);
    final int day = _int(subValues['repay_day']);

    return <String, Object?>{
      'main': <String, Object?>{
        ...mainValues,
        'end_date': _lastDue(startAt, 'month', terms, day)
            .millisecondsSinceEpoch,
      },
      'sub': <String, Object?>{
        ...subValues,
        'paid_terms': 0,
        'remaining_principal': _s(amount),
        'annual_rate': annual,
        'per_term_fee_rate': feeRate,
        'overdue_penalty_rate': _rate(subValues['overdue_penalty_rate']),
      },
    };
  }

  /// IF-Z13 / IF-Z14：新建时只生成**第一条** pending，remaining_after 留空。
  /// 【所属模块】service/ledger · 还款计划
  /// 【实现功能】按次表参数算首条待还的本金 / 利息 / 手续费与应还日，写入一张还款附表；补录时从第 opening+1 期起算、应还日顺推、本息按剩余本金与剩余期数重算；一次性类不排期。
  /// 【使用限制】只在「新建」时机调用；禁止一次生成全部期数；必须在事务内；subId 为次表主键；期初值取 sub 的 opening_paid_terms。
  /// 【入参与结果】收 txn / liabilityId / subId / 是否分期 / 次表字段 Map；返回新 pending 记录 id，一次性类返回 -1。
  /// 【异常与调用方处理】参数缺失抛 ArgumentError；DAO/CHECK 异常上抛并回滚；调用方不得用返回值写账户余额。
  Future<int> createFirstPendingIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required int subId,
    required bool isInstallment,
    required Map<String, Object?> sub,
    required Map<String, Object?> main,
  }) async {
    if (!isInstallment) {
      final String method = (sub['repay_method'] ?? '').toString();
      if (method == 'lump_sum' || method == 'revolving') return -1;
    }
    final String table = isInstallment ? _instRepay : _loanRepay;
    final int start = _int(main['start_date']);
    final DateTime startAt = DateTime.fromMillisecondsSinceEpoch(start);
    final String unit = isInstallment ? 'month' : (sub['term_unit'] ?? 'month').toString();
    final int day = _int(sub['repay_day']);
    // 补录的债从第 opening+1 期起算：应还日按同一套日期推算顺推 opening 个周期，
    // 本息按剩余本金与剩余期数重算，仍只生成这一条 pending。
    final int opening = _int(sub['opening_paid_terms']);
    DateTime due = _firstDue(startAt, unit, day);
    for (int i = 0; i < opening; i++) {
      due = _nextDue(due, unit, day);
    }
    final _Period p = _firstPeriod(sub, isInstallment: isInstallment);
    return dao.insert(txn, table, <String, Object?>{
      'liability_id': liabilityId,
      'sub_liability_id': subId,
      'record_source': 'auto',
      'term_no': opening + 1,
      'due_at': due.millisecondsSinceEpoch,
      'principal_part': _s(p.principal),
      'interest_part': _s(p.interest),
      'fee': _s(p.fee),
      'penalty_amount': '0',
      'state': due.isBefore(DateTime.now()) ? 'overdue' : 'pending',
      'remaining_after': null,
      'manual_adjusted': 0,
      'note': '',
      ..._stamp(),
    });
  }

  /// IF-Z15：还完当期后生成**下一条** pending。
  /// 【所属模块】service/ledger · 还款计划
  /// 【实现功能】按上一条到期日顺推一个完整周期，用还后剩余本金重算本息，尾差全放末期；新记录若已过应还日直接标逾期。
  /// 【使用限制】只在「执行还款动作」时机调用；未来永远只有一条 pending；不预填 remaining_after；必须在事务内。
  /// 【入参与结果】收 txn / liabilityId / subId / 上一条记录 / 次表字段 / 还后剩余本金 / 已还期数；返回新 pending id，已结清返回 null。
  /// 【异常与调用方处理】剩余本金 < 0 抛 ArgumentError；已结清或已有 pending 抛 StateError；DAO 异常上抛并回滚。
  Future<int?> generateNextPendingIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required int subId,
    required Map<String, Object?> previous,
    required Map<String, Object?> sub,
    required double remaining,
    required int paidTerms,
    required bool isInstallment,
    required bool settled,
  }) async {
    if (settled || remaining <= 0) return null;
    final String table = isInstallment ? _instRepay : _loanRepay;
    final int existing = _int((await txn.query(
      table,
      columns: <String>['id'],
      where: 'liability_id = ? AND state IN (?, ?)',
      whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
      limit: 1,
    )).firstOrNull?['id']);
    if (existing > 0) {
      throw StateError('已有一条待还记录，不能重复生成下一条');
    }
    final int termNo = _int(previous['term_no']) + 1;
    final int totalTerms = _int(sub['total_terms']);
    if (!isInstallment && totalTerms > 0 && termNo > totalTerms) return null;
    if (isInstallment && termNo > totalTerms) return null;

    final String unit = isInstallment ? 'month' : (sub['term_unit'] ?? 'month').toString();
    final int day = _int(sub['repay_day']);
    final DateTime prevDue = DateTime.fromMillisecondsSinceEpoch(
        _int(previous['due_at']));
    final DateTime due = _nextDue(prevDue, unit, day);
    final _Period p = _periodAt(
      sub,
      isInstallment: isInstallment,
      remaining: remaining,
      termNo: termNo,
      totalTerms: totalTerms,
    );
    return dao.insert(txn, table, <String, Object?>{
      'liability_id': liabilityId,
      'sub_liability_id': subId,
      'record_source': 'auto',
      'term_no': termNo,
      'due_at': due.millisecondsSinceEpoch,
      'principal_part': _s(p.principal),
      'interest_part': _s(p.interest),
      'fee': _s(p.fee),
      'penalty_amount': '0',
      'state': due.isBefore(DateTime.now()) ? 'overdue' : 'pending',
      'remaining_after': null,
      'manual_adjusted': 0,
      'note': '',
      ..._stamp(),
    });
  }

  /// IF-Z16：执行一期还款（债务侧完整一步）。
  /// 【所属模块】service/ledger · 还款动作
  /// 【实现功能】写回当期实还 / remaining_after，同步次表 paid_terms 与 remaining_principal、主表 status 与总亏损恒等式结果、生成下一条 pending，并在结清时同步抵押状态。
  /// 【使用限制】必须由 AzRepaymentService 经 uow.run 调用；本方法不写账户流水、不刷新快照；remaining_after 只在此时填、末期强制置 0；同一期只留一条 paid；**只还本期**，超出当期应还的金额一律拒绝并引导到 IF-Z17 提前还款。
  /// 【入参与结果】收 txn / liabilityId / planId / 实还金额 / 还款时间 / 还款账户 id / 可选 fee；返回 AzRepayOutcome，调用方必须 await。
  /// 【异常与调用方处理】金额 <= 0、无 pending、账户无效抛 ArgumentError / StateError；DAO/CHECK 异常上抛，账户出账失败时本方法已写 SQL 由外层一并回滚。
  Future<AzRepayOutcome> markPlanPaidIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required int planId,
    required double repaidAmount,
    required DateTime repaidAt,
    int? repayAccountId,
    double? fee,
    bool isInstallment = false,
  }) async {
    if (repaidAmount <= 0) throw ArgumentError('还款金额必须大于 0');
    final String repayTable = isInstallment ? _instRepay : _loanRepay;
    final String subTable = isInstallment ? _instSub : _loanSub;
    final Map<String, Object?>? plan = (await txn.query(
      repayTable,
      where: 'id = ? AND liability_id = ?',
      whereArgs: <Object?>[planId, liabilityId],
      limit: 1,
    )).firstOrNull;
    if (plan == null) throw StateError('找不到这条待还记录');
    final String state = (plan['state'] ?? '').toString();
    if (state == 'paid' || state == 'cancelled') {
      throw StateError('这一期已经还过或已取消');
    }
    final Map<String, Object?>? subRow = (await txn.query(
      subTable,
      where: 'liability_id = ?',
      whereArgs: <Object?>[liabilityId],
      limit: 1,
    )).firstOrNull;
    if (subRow == null) throw StateError('找不到这笔债的次表记录');
    final Map<String, Object?>? mainRow = (await txn.query(
      _main,
      where: 'id = ?',
      whereArgs: <Object?>[liabilityId],
      limit: 1,
    )).firstOrNull;
    if (mainRow == null) throw StateError('找不到这笔债的主表记录');

    final int accountId =
        await resolveRepayAccountIn(txn, liabilityId: liabilityId,
            preferred: repayAccountId);
    final double before = _num(subRow['remaining_principal']);
    final double principal = _num(plan['principal_part']);
    final double planFee = fee ?? _num(plan['fee']);
    // 当期应还合计走唯一口径；fee 允许还款时人工覆盖，叠上差额即可。
    final double dueTotal =
        dueTotalOf(plan) + (fee == null ? 0 : fee - _num(plan['fee']));
    // 架-2：还本期只还当前一期，不能顺带提前冲本金；多出的钱引导到
    // 「提前还款」唯一入口（IF-Z17），不在这里造第二个入口。
    if (repaidAmount > dueTotal + 1e-9) {
      throw ArgumentError('还本期只还当期；多出部分请走「提前还款」');
    }
    double after = before - principal;
    if (after < 0) after = 0;
    final bool settled = after <= 0;
    final int now = repaidAt.millisecondsSinceEpoch;

    await dao.update(txn, repayTable, planId, <String, Object?>{
      'state': 'paid',
      'repaid_at': now,
      'repaid_amount': _s(repaidAmount),
      'repay_account_id': accountId,
      'remaining_after': _s(after),
      'fee': _s(planFee),
      'updated_at': now,
    });

    final int paidTerms = _int(subRow['paid_terms']) + 1;
    await dao.update(txn, subTable, _int(subRow['id']), <String, Object?>{
      'paid_terms': paidTerms,
      'remaining_principal': _s(after),
      'updated_at': now,
    });

    // total_loss 是 TEXT 列；分期 / 贷款由调用方显式传，不再猜 liability_type
    // 的取值（库里写的是中文 code「分期」，永远不等于 'installment'）。
    final String totalLoss = await recomputeTotalLossIn(
      txn,
      liabilityId: liabilityId,
      isInstallment: isInstallment,
    );
    await dao.update(txn, _main, liabilityId, <String, Object?>{
      'total_loss': totalLoss,
      'status': settled ? 'settled' : 'normal',
      'updated_at': now,
    });

    final int? nextId = await generateNextPendingIn(
      txn,
      liabilityId: liabilityId,
      subId: _int(subRow['id']),
      previous: <String, Object?>{
        'term_no': plan['term_no'],
        'due_at': plan['due_at'],
      },
      sub: subRow,
      remaining: after,
      paidTerms: paidTerms,
      isInstallment: isInstallment,
      settled: settled,
    );
    if (nextId != null && _isOverdue(await _rowById(txn, repayTable, nextId))) {
      await dao.update(txn, _main, liabilityId,
          <String, Object?>{'status': 'overdue', 'updated_at': now});
    }
    if (settled) {
      final int assetId = isInstallment ? 0 : _int(subRow['link_asset_id']);
      if (assetId > 0) {
        await syncMortgageStateIn(txn, assetId: assetId);
      }
    }
    return AzRepayOutcome(
      repayId: planId,
      amount: repaidAmount,
      repayAccountId: accountId,
      mountCreditcardId: isInstallment
          ? _nullableInt(subRow['mount_creditcard_id'])
          : null,
      settled: settled,
      nextPendingId: nextId,
    );
  }

  /// IF-Z17：贷款主动提前还款（record_source='user'）。
  /// 【所属模块】service/ledger · 提前还款
  /// 【实现功能】按「是否还本期」两分支拆分实还金额，算违约金，重算剩余本金与当期待还；同一期只留一条 paid。
  /// 【使用限制】软件不判断该不该收违约金、不判断计费基数与年限分档；违约金只取用户填的金额，留空按 0；`penaltyEstimate` 算出的参考值仅供弹层展示、不得带进写库路径；违约金已含在实还金额中，不另写账户流水；选「还本期」时原 auto 计划改「已取消」；不展示省多少利息一类推演结论。
  /// 【入参与结果】收 txn / liabilityId / 实还金额 / 还款时间 / 还款账户 / 是否还本期 / 是否有违约金 / 用户填的违约金；返回 user 记录 id 与实还金额封装的 AzRepayOutcome。
  /// 【异常与调用方处理】金额 <= 0、当期无 auto 计划可取消抛 ArgumentError / StateError；DAO 异常上抛并回滚。
  Future<AzRepayOutcome> prepayLoanIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required double repaidAmount,
    required DateTime repaidAt,
    int? repayAccountId,
    required bool payCurrentTerm,
    required bool hasPenalty,
    double? penaltyOverride,
  }) async {
    if (repaidAmount <= 0) throw ArgumentError('还款金额必须大于 0');
    final Map<String, Object?>? sub = (await txn.query(
      _loanSub, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
      limit: 1)).firstOrNull;
    if (sub == null) throw StateError('找不到这笔贷款的次表记录');
    final double before = _num(sub['remaining_principal']);
    if (before <= 0) throw StateError('这笔贷款已经结清');
    final int accountId = await resolveRepayAccountIn(txn,
        liabilityId: liabilityId, preferred: repayAccountId);
    final int now = repaidAt.millisecondsSinceEpoch;
    final double rate = _rate(sub['prepay_penalty_rate']);

    Map<String, Object?>? plan;
    double currentTotal = 0;
    double penalty = 0;
    int paidTerms = _int(sub['paid_terms']);
    double after;

    // 一次性还清 / 随借随还**没有自动计划**：找不到 pending 时不能抛错，
    // 否则这两类债永远还不了（文档 IF-Z17：它们是唯一由用户新建记录的情形）。
    if (payCurrentTerm) {
      plan = (await txn.query(
        _loanRepay,
        where: 'liability_id = ? AND state IN (?, ?)',
        whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
        orderBy: 'term_no ASC',
        limit: 1,
      )).firstOrNull;
      if (plan != null) {
        currentTotal = dueTotalOf(plan);
      }
    }
    // 原 auto 计划被标 cancelled 后，挂在它上面的逾期罚息不能凭空消失：
    // penalty_amount 是「本条记录费用合计」，必须随这笔 user 记录承接留痕。
    // 全程整数分，避免两段两位小数相加的 double 噪声。
    final int planPenaltyCents =
        plan == null ? 0 : _cents(plan['penalty_amount']);
    // 原 auto 计划里由用户填的本期费用也不能丢：dueTotalOf 计入了 fee，
    // 新 user 记录若硬写 0，详情页「费用」一列就会少一块。
    final int planFeeCents = plan == null ? 0 : _cents(plan['fee']);
    final double balance = repaidAmount - currentTotal;
    final double prepayPrincipal = balance > 0 ? balance : 0;
    // 违约金是「占用本次实还金额」的一段标注，不是另一次扣款：
    // 只允许 0..本次实还之间，越界属于明确录入错误，事务内拒绝并回滚。
    if (penaltyOverride != null && penaltyOverride < 0) {
      throw ArgumentError('违约金金额不能小于 0');
    }
    // 违约金输入默认 0、留空按 0：参考值只是给用户看的数，不作为实际可用值。
    penalty = _floor2(hasPenalty ? (penaltyOverride ?? 0) : 0);
    final int penaltyCents = _cents(penalty);
    final List<String> feeNotes = <String>[
      if (planPenaltyCents > 0)
        '承接当期罚费 ${_formatCents(planPenaltyCents)} 元',
      if (penaltyCents > 0) '提前还款违约金 ${_formatCents(penaltyCents)} 元',
    ];
    if (penalty > repaidAmount + 1e-9) {
      throw ArgumentError('违约金金额不能超过本次实还金额（它含在这一笔里）');
    }
    // 违约金大于「可用于提前还款的部分」时不硬拦：用户已在弹层确认过
    // 这种填法，软件容纳事实、不审判事实。这里只把冲本金金额夹到 0，
    // 否则 remainingPayPrincipal 为负会让 after 变大、剩余本金不降反升；
    // 差额由恒等式（累计实还 − 累计已还本金）自然计入总亏损。
    final double payPrincipal = prepayPrincipal - penalty;
    final double remainingPayPrincipal = payPrincipal > 0 ? payPrincipal : 0;
    final double planPrincipal = plan == null ? 0 : _num(plan['principal_part']);
    after = before - planPrincipal - remainingPayPrincipal;
    if (plan != null) {
      paidTerms += 1;
      await dao.update(txn, _loanRepay, _int(plan['id']),
          <String, Object?>{'state': 'cancelled', 'updated_at': now});
    } else if (!payCurrentTerm) {
      // 不还本期：当期仍是 pending，只按新剩余本金重算它，不生成下期。
      await _recurrentPending(txn, liabilityId, _loanRepay, sub, after);
    }
    if (after < 0) after = 0;
    final bool settled = after <= 0;

    final int repayId = await dao.insert(txn, _loanRepay, <String, Object?>{
      'liability_id': liabilityId,
      'sub_liability_id': _int(sub['id']),
      'record_source': 'user',
      'term_no': plan == null ? null : _int(plan['term_no']),
      'due_at': now,
      'principal_part': _s(before - after),
      'interest_part': _s(plan == null ? 0 : _num(plan['interest_part'])),
      'fee': _formatCents(planFeeCents),
      'penalty_amount': _formatCents(planPenaltyCents + penaltyCents),
      'state': 'paid',
      'repaid_at': now,
      'repaid_amount': _s(repaidAmount),
      'repay_account_id': accountId,
      'remaining_after': _s(after),
      'manual_adjusted': 0,
      'note': feeNotes.join('；'),
      ..._stamp(),
    });
    await dao.update(txn, _loanSub, _int(sub['id']), <String, Object?>{
      'paid_terms': paidTerms,
      'remaining_principal': _s(after),
      'updated_at': now,
    });
    await dao.update(txn, _main, liabilityId, <String, Object?>{
      'total_loss': await recomputeTotalLossIn(
          txn, liabilityId: liabilityId, isInstallment: false),
      'status': settled ? 'settled' : 'normal',
      'updated_at': now,
    });
    // 还完本期后必须生成下一条 pending，否则未来没有任何待还记录，
    // 「还本期」入口会永久失效（运行模型硬-2）。
    int? nextId;
    if (!settled && plan != null) {
      nextId = await generateNextPendingIn(
        txn,
        liabilityId: liabilityId,
        subId: _int(sub['id']),
        previous: <String, Object?>{
          'term_no': plan['term_no'],
          'due_at': plan['due_at'],
        },
        sub: sub,
        remaining: after,
        paidTerms: paidTerms,
        isInstallment: false,
        settled: false,
      );
    }
    if (settled && _int(sub['link_asset_id']) > 0) {
      await syncMortgageStateIn(txn, assetId: _int(sub['link_asset_id']));
    }
    return AzRepayOutcome(
      repayId: repayId,
      amount: repaidAmount,
      repayAccountId: accountId,
      mountCreditcardId: null,
      settled: settled,
      nextPendingId: nextId,
    );
  }

  /// IF-Z25：撤回最后一次还款（防误输金额 / 误选状态的纠错入口）。
  /// 【所属模块】service/ledger · 还款撤回
  /// 【实现功能】找出最后一笔 paid，改状态为 withdrawn 留痕；逆推还款前剩余本金与已还期数，作废该次生成的下一条 pending，按三种还款形态恢复还款前的待还计划（当期本息用与生成计划同源的 `_periodAt` 恢复），重算主表总亏损与状态、同步抵押状态；返回供编排层写账户冲正流水的结果。
  /// 【使用限制】只做贷款、只撤最后一次有效 paid、不物理删除任何记录；被撤回记录不参与恒等式与累计口径；不写账户流水、不刷新快照；恢复计划按 due_at 现算 pending/overdue，不做定时累计；必须由 AzRepaymentService 经 uow.run 调用。
  /// 【入参与结果】收 txn / liabilityId；返回 AzWithdrawOutcome（含实还金额与还款账户），调用方必须 await。
  /// 【异常与调用方处理】无可撤回记录 / 缺次表抛 StateError；DAO / CHECK 异常上抛由外层事务整体回滚；调用方自行 try/catch 提示「撤回未生效」。
  Future<AzWithdrawOutcome> withdrawLastRepayIn(
    DatabaseExecutor txn, {
    required int liabilityId,
  }) async {
    final Map<String, Object?>? target = (await txn.query(
      _loanRepay,
      where: 'liability_id = ? AND state = ?',
      whereArgs: <Object?>[liabilityId, 'paid'],
      orderBy: 'repaid_at DESC, id DESC',
      limit: 1,
    )).firstOrNull;
    if (target == null) throw StateError('没有可撤回的还款记录');
    final Map<String, Object?>? sub = (await txn.query(
      _loanSub, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
      limit: 1)).firstOrNull;
    if (sub == null) throw StateError('找不到这笔贷款的次表记录');
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int targetId = _int(target['id']);
    final double repaidAmount = _num(target['repaid_amount']);
    final int accountId = _int(target['repay_account_id']);
    // 构-7「一值三用」的逆运算：还后余额 + 本次冲本金 = 还款前剩余本金。
    final double before = _floor2(
        _num(target['remaining_after']) + _num(target['principal_part']));
    final bool advanced = target['term_no'] != null;
    final int paidTerms = _int(sub['paid_terms']) - (advanced ? 1 : 0);
    final int? termNo = advanced ? _int(target['term_no']) : null;

    // ① 该次还款生成的下一条 pending 作废：留 cancelled 痕迹，不物理删除。
    if (termNo != null) {
      await txn.update(
        _loanRepay,
        <String, Object?>{'state': 'cancelled', 'updated_at': now},
        where: 'liability_id = ? AND term_no = ? AND record_source = ? '
            'AND state IN (?, ?)',
        whereArgs: <Object?>[
          liabilityId, termNo + 1, 'auto', 'pending', 'overdue'
        ],
      );
    }
    // ② 恢复还款前的待还计划：三种还款形态各回各的起点。
    final String source = (target['record_source'] ?? '').toString();
    int? restoredPlanId;
    if (source == 'auto') {
      // 还本期：还款前那条计划就是 target 自己。克隆一条等价计划顶上，
      // target 留作 withdrawn 留痕（数值列一字不改、repaid_* 不进新计划）。
      restoredPlanId = await dao.insert(txn, _loanRepay, <String, Object?>{
        'liability_id': liabilityId,
        'sub_liability_id': target['sub_liability_id'],
        'record_source': 'auto',
        'term_no': target['term_no'],
        'due_at': target['due_at'],
        'principal_part': target['principal_part'],
        'interest_part': target['interest_part'],
        'fee': target['fee'],
        'penalty_amount': target['penalty_amount'],
        'state': _planState(target['due_at']),
        'remaining_after': null,
        'manual_adjusted': target['manual_adjusted'],
        'note': '撤回还款后恢复的待还计划',
        ..._stamp(),
      });
    } else if (termNo != null) {
      // 提前还款且先还本期：原 auto 计划被标 cancelled，本息仍在，恢复状态即可。
      final Map<String, Object?>? cancelled = (await txn.query(
        _loanRepay,
        where: 'liability_id = ? AND term_no = ? AND record_source = ? '
            'AND state = ?',
        whereArgs: <Object?>[liabilityId, termNo, 'auto', 'cancelled'],
        orderBy: 'id DESC',
        limit: 1,
      )).firstOrNull;
      if (cancelled != null) {
        restoredPlanId = _int(cancelled['id']);
        await dao.update(txn, _loanRepay, restoredPlanId,
            <String, Object?>{
              'state': _planState(cancelled['due_at']),
              'updated_at': now,
            });
      }
    } else {
      // 提前还款但不还本期：当期 pending 本息曾被 _recurrentPending 就地重算，
      // 用与生成计划同源的 _periodAt 按回溯本金恢复，不另造一套公式。
      final Map<String, Object?>? live = (await txn.query(
        _loanRepay,
        where: 'liability_id = ? AND state IN (?, ?)',
        whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
        orderBy: 'term_no ASC',
        limit: 1,
      )).firstOrNull;
      if (live != null) {
        final _Period p = _periodAt(
          sub,
          isInstallment: false,
          remaining: before,
          termNo: _int(live['term_no']),
          totalTerms: _int(sub['total_terms']),
        );
        await dao.update(txn, _loanRepay, _int(live['id']), <String, Object?>{
          'principal_part': _s(p.principal),
          'interest_part': _s(p.interest),
          'fee': _s(p.fee),
          'updated_at': now,
        });
      }
    }
    // ③ 被撤回记录只改状态与说明，金额 / 时间 / 账户 / 本息全部留痕。
    await dao.update(txn, _loanRepay, targetId, <String, Object?>{
      'state': 'withdrawn',
      'note': '已撤回（原记录保留，不计入累计）',
      'updated_at': now,
    });
    // ④ 次表与主表回溯：total_loss 走同一个恒等式，withdrawn 自动被排除。
    await dao.update(txn, _loanSub, _int(sub['id']), <String, Object?>{
      'paid_terms': paidTerms,
      'remaining_principal': _s(before),
      'updated_at': now,
    });
    await dao.update(txn, _main, liabilityId, <String, Object?>{
      'total_loss': await recomputeTotalLossIn(
          txn, liabilityId: liabilityId, isInstallment: false),
      'status': await _currentStatusIn(txn, liabilityId),
      'updated_at': now,
    });
    if (_int(sub['link_asset_id']) > 0) {
      await syncMortgageStateIn(txn, assetId: _int(sub['link_asset_id']));
    }
    return AzWithdrawOutcome(
      repayId: targetId,
      amount: repaidAmount,
      repayAccountId: accountId,
      restoredRemaining: before,
      restoredPlanId: restoredPlanId,
    );
  }

  /// 按应还日现算恢复后的计划状态（IF-Z20 同款：软件不打开不处理数据）。
  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】应还日已过标 overdue，否则 pending。
  /// 【使用限制】只读入参；不做定时跨天累计。
  /// 【入参与结果】收 due_at 原始值；返回状态字符串。
  /// 【异常与调用方处理】不抛异常；due_at 为空按 pending。
  String _planState(Object? dueAt) {
    final int due = _int(dueAt);
    return due > 0 && due < DateTime.now().millisecondsSinceEpoch
        ? 'overdue'
        : 'pending';
  }

  /// 恢复后主表状态：有逾期计划优先逾期，否则正常；结清只由还款动作写。
  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】查当前待还 / 逾期计划，推导主表 status。
  /// 【使用限制】只读；必须在事务内；不读 withdrawn / cancelled 记录。
  /// 【入参与结果】收 txn / liabilityId；返回状态字符串。
  /// 【异常与调用方处理】查询异常上抛由外层事务回滚。
  Future<String> _currentStatusIn(
      DatabaseExecutor txn, int liabilityId) async {
    final List<Map<String, Object?>> rows = await txn.query(
      _loanRepay,
      columns: <String>['state'],
      where: 'liability_id = ? AND state IN (?, ?)',
      whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
    );
    for (final Map<String, Object?> r in rows) {
      if ((r['state'] ?? '').toString() == 'overdue') return 'overdue';
    }
    return 'normal';
  }

  /// 按提前结清规则算「本次实还」的五段构成与合计（唯一真源，统-18 / 统-24）。
  /// 【所属模块】service/ledger · 分期结清
  /// 【实现功能】由分期总额 / 剩余本金 / 期数 / 两个费率与 `settle_rule` 算出五段金额；弹层构成行与 `settleInstallmentIn` 写库都只调它。
  /// 【使用限制】纯计算、不读库、不校验规则合法性；等本等费下每期息费的计费基数恒为 `installmentAmount`，不随剩余本金递减；`charge_all_remaining` 的剩余期数夹到 0；`ratio_of_remaining` 按剩余本金比例（现实违约金口径）并走 `_floor2` 同款截断；缺输入按 0，由服务层兜必填校验。
  /// 【入参与结果】收次表事实与规则 / 比例 / 服务费；返回 `AzSettleBreakdown`。
  /// 【异常与调用方处理】不抛异常；未知规则返回只有本金与本期息费的基础构成。
  static AzSettleBreakdown settleBreakdownOf({
    required double installmentAmount,
    required double remainingPrincipal,
    required int paidTerms,
    required int totalTerms,
    required double annualRate,
    required double perTermFeeRate,
    required String rule,
    double? ratio,
    double? serviceFee,
  }) {
    // 国内信用卡 / 消费分期真实账单是「等本等费」：每期手续费 =
    // 分期本金总额 × 每期手续费率，每期固定、不随剩余本金递减；
    // 每期利息（或称分期利息）同样按分期总额为基数。与逐期生成计划的
    // `_periodAt` 分期分支共用同一套 `_floor2` 截断，构成行与落库逐分一致。
    final double perTermFee = _floor2(installmentAmount * perTermFeeRate);
    final double perTermInterest = _floor2(installmentAmount * annualRate / 12);
    final int restTerms = totalTerms - paidTerms - 1;
    double remainingFee = 0;
    double extraFee = 0;
    switch (rule) {
      case 'waive_unbilled':
        break;
      case 'charge_all_remaining':
        remainingFee = perTermFee * (restTerms > 0 ? restTerms : 0);
        break;
      case 'charge_one_more':
        remainingFee = perTermFee;
        break;
      case 'ratio_of_remaining':
        extraFee = _floor2(remainingPrincipal * (ratio ?? 0));
        break;
      case 'extra_service_fee':
        extraFee = serviceFee ?? 0;
        break;
    }
    return AzSettleBreakdown(
      remainingPrincipal: remainingPrincipal,
      perTermInterest: perTermInterest,
      perTermFee: perTermFee,
      remainingFee: remainingFee,
      extraFee: extraFee,
      total: remainingPrincipal +
          perTermInterest +
          perTermFee +
          remainingFee +
          extraFee,
    );
  }

  /// IF-Z18：分期提前还清（信用卡 / 消费分期的常规操作）。
  /// 【所属模块】service/ledger · 分期结清
  /// 【实现功能】按 `settle_rule` 五值算出参考构成（各段息费），实还金额取用户填的 `repaidAmount` 写一条已还记录；当期 `auto` 计划改「已取消」，剩余本金归零、主表标 `settled`。
  /// 【使用限制】`settle_rule` 五值必须校验；`ratio_of_remaining` / `extra_service_fee` 要求对应输入；同一次收费只进 `fee` 或 `penalty_amount` 一列；`settleBreakdownOf` 的合计**只作参考提示值**，不代表实际值、不代替用户输入、不做金额比对验证；无论实还额能否覆盖参考值，确认还清后一律结清，不生成后续待还计划。
  /// 【入参与结果】收 txn / liabilityId / 实还金额 / 时间 / 账户 / 结清规则 / 比例 / 服务费；返回 `AzRepayOutcome`（`amount` 为用户填的实还金额）。
  /// 【异常与调用方处理】实还金额 <= 0、规则非法、必填输入缺失抛 `ArgumentError`；DAO 异常上抛并回滚。
  Future<AzRepayOutcome> settleInstallmentIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required double repaidAmount,
    required DateTime repaidAt,
    int? repayAccountId,
    required String settleRule,
    double? ruleRatio,
    double? serviceFee,
  }) async {
    if (repaidAmount <= 0) throw ArgumentError('实还金额必须大于 0');
    if (!_settleRules.contains(settleRule)) {
      throw ArgumentError('提前结清规则只能是五种之一：$settleRule');
    }
    if (settleRule == 'ratio_of_remaining' &&
        (ruleRatio == null || ruleRatio < 0)) {
      throw ArgumentError('按剩余本金比例必须填比例');
    }
    if (settleRule == 'extra_service_fee' &&
        (serviceFee == null || serviceFee < 0)) {
      throw ArgumentError('另收服务费必须填金额');
    }
    final Map<String, Object?>? sub = (await txn.query(
      _instSub, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
      limit: 1)).firstOrNull;
    if (sub == null) throw StateError('找不到这笔分期的次表记录');
    final double before = _num(sub['remaining_principal']);
    if (before <= 0) throw StateError('这笔分期已经结清');
    final int accountId = await resolveRepayAccountIn(txn,
        liabilityId: liabilityId, preferred: repayAccountId);
    final int now = repaidAt.millisecondsSinceEpoch;
    final int paidTerms = _int(sub['paid_terms']);
    final List<Map<String, Object?>> plans = await txn.query(
      _instRepay,
      where: 'liability_id = ? AND state IN (?, ?)',
      whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
      orderBy: 'term_no ASC',
      limit: 1,
    );
    final Map<String, Object?>? plan = plans.firstOrNull;
    // 唯一真源：弹层参考构成与各段息费写库共用同一份金额构成，不另拼相加式。
    // breakdown.total 只是参考提示值，实际扣款与落库金额取用户填的 repaidAmount。
    final AzSettleBreakdown breakdown = settleBreakdownOf(
      installmentAmount: _num(sub['installment_amount']),
      remainingPrincipal: before,
      paidTerms: paidTerms,
      totalTerms: _int(sub['total_terms']),
      annualRate: _rate(sub['annual_rate']),
      perTermFeeRate: _rate(sub['per_term_fee_rate']),
      rule: settleRule,
      ratio: ruleRatio,
      serviceFee: serviceFee,
    );
    final double effectiveAmount = repaidAmount;
    final String note = '提前还清规则：$settleRule；'
        '本期手续费 ${_s(breakdown.perTermFee)} 元、'
        '本期利息 ${_s(breakdown.perTermInterest)} 元、'
        '剩余手续费 ${_s(breakdown.remainingFee)} 元、'
        '额外费用 ${_s(breakdown.extraFee)} 元；'
        '按规则参考合计 ${_s(breakdown.total)} 元，'
        '本次实还 ${_s(effectiveAmount)} 元由用户填写';
    if (plan != null) {
      await dao.update(txn, _instRepay, _int(plan['id']),
          <String, Object?>{'state': 'cancelled', 'updated_at': now});
    }
    final int repayId = await dao.insert(txn, _instRepay, <String, Object?>{
      'liability_id': liabilityId,
      'sub_liability_id': _int(sub['id']),
      'record_source': 'user',
      'term_no': paidTerms + 1,
      'due_at': now,
      'principal_part': _s(before),
      'interest_part': _s(breakdown.perTermInterest),
      // 原 auto 计划被标 cancelled 后，它上面那笔本期手续费不能凭空消失：
      // fee 是「本条记录手续费合计」，整数分承接本期 + 剩余各期两段，
      // 与参考构成行同源；否则 note 写着本期手续费、库里却查不到。
      'fee': _formatCents(
          _cents(breakdown.perTermFee) + _cents(breakdown.remainingFee)),
      'penalty_amount': _s(breakdown.extraFee),
      'settle_rule': settleRule,
      'settle_rule_ratio': settleRule == 'ratio_of_remaining' ? ruleRatio : null,
      'settle_service_fee': settleRule == 'extra_service_fee'
          ? _s(serviceFee ?? 0)
          : null,
      'state': 'paid',
      'repaid_at': now,
      'repaid_amount': _s(effectiveAmount),
      'repay_account_id': accountId,
      'remaining_after': _s(0.0),
      'manual_adjusted': 0,
      'note': note,
      ..._stamp(),
    });
    await dao.update(txn, _instSub, _int(sub['id']), <String, Object?>{
      'remaining_principal': _s(0.0),
      'updated_at': now,
    });
    await dao.update(txn, _main, liabilityId, <String, Object?>{
      'total_loss': await recomputeTotalLossIn(
          txn, liabilityId: liabilityId, isInstallment: true),
      'status': 'settled',
      'updated_at': now,
    });
    return AzRepayOutcome(
      repayId: repayId,
      amount: effectiveAmount,
      repayAccountId: accountId,
      mountCreditcardId: _nullableInt(sub['mount_creditcard_id']),
      settled: true,
      nextPendingId: null,
    );
  }

  /// IF-Z19：随借随还支取。
  /// 【所属模块】service/ledger · 贷款支取
  /// 【实现功能】写一条支取记录并同步增加 remaining_principal，为按日单利分段计息提供日期与金额载体。
  /// 【使用限制】只给 revolving 用；累计支取不超过 loan_amount；不写账户流水。
  /// 【入参与结果】收 txn / liabilityId / 支取金额 / 时间 / 备注；返回支取记录 id。
  /// 【异常与调用方处理】金额 <= 0、超额、非 revolving、已结清抛 ArgumentError / StateError；DAO 异常上抛并回滚。
  Future<int> loanDrawIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required double drawAmount,
    required DateTime drawnAt,
    String note = '',
  }) async {
    if (drawAmount <= 0) throw ArgumentError('支取金额必须大于 0');
    final Map<String, Object?>? sub = (await txn.query(
      _loanSub, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
      limit: 1)).firstOrNull;
    if (sub == null) throw StateError('找不到这笔贷款的次表记录');
    if ((sub['repay_method'] ?? '').toString() != 'revolving') {
      throw StateError('只有随借随还才能登记支取');
    }
    final double limit = _num(sub['loan_amount']);
    final double used = _num(sub['remaining_principal']);
    if (used + drawAmount > limit + 0.001) {
      throw ArgumentError('累计支取不能超过循环额度 ${_s(limit)} 元');
    }
    final int now = drawnAt.millisecondsSinceEpoch;
    final int id = await dao.insert(txn, _loanDraw, <String, Object?>{
      'liability_id': liabilityId,
      'sub_liability_id': _int(sub['id']),
      'draw_amount': _s(drawAmount),
      'drawn_at': now,
      'note': note,
      ..._stamp(),
    });
    await dao.update(txn, _loanSub, _int(sub['id']), <String, Object?>{
      'remaining_principal': _s(used + drawAmount),
      'updated_at': now,
    });
    return id;
  }

  /// IF-Z20：逾期扫描（用户打开 / 操作时现算现标）。
  /// 【所属模块】service/ledger · 逾期状态机
  /// 【实现功能】过 due_at 未还的记录改「逾期」、主表改「逾期」，按逾期本金与未付期内利息算罚息 + 复利写 penalty_amount 并计入 total_loss。
  /// 【使用限制】不做定时跨天累计；该记录还款前不生成下一条；直到生成正常 pending 主表才回「正常」；两张还款附表共用。
  /// 【入参与结果】收 txn / liabilityId / 当前时间 / 是否分期；返回本次标逾期条数，必须 await。
  /// 【异常与调用方处理】时间非法抛 ArgumentError；DAO 异常上抛并回滚；调用方不得把结果写回账户余额。
  Future<int> overdueScanIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required DateTime now,
    bool isInstallment = false,
  }) async {
    final String repayTable = isInstallment ? _instRepay : _loanRepay;
    final String subTable = isInstallment ? _instSub : _loanSub;
    final Map<String, Object?>? sub = (await txn.query(
      subTable, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
      limit: 1)).firstOrNull;
    if (sub == null) return 0;
    final double rate = _rate(sub['overdue_penalty_rate']);
    final List<Map<String, Object?>> rows = await txn.query(
      repayTable,
      where: 'liability_id = ? AND state IN (?, ?) AND due_at < ?',
      whereArgs: <Object?>[liabilityId, 'pending', 'overdue',
          now.millisecondsSinceEpoch],
    );
    int changed = 0;
    for (final Map<String, Object?> row in rows) {
      final DateTime due = DateTime.fromMillisecondsSinceEpoch(
          _int(row['due_at']));
      final int days = now.difference(due).inDays;
      if (days < 0) continue;
      final double principal = _num(row['principal_part']);
      final double unpaidInterest = _num(row['interest_part']);
      final double penalty = _floor2(principal * rate / 365 * days) +
          _floor2(unpaidInterest * rate / 365 * days);
      // 罚息按「截至当前的总天数」重算覆盖，不逐日累加；
      // 旧的构成说明先删掉再写新的，避免每次打开都堆一行 / 天数过时。
      final String oldNote = (row['note'] ?? '').toString().replaceAll(
          RegExp(r'；?逾期 \d+ 天罚息\+复利 [\d.]+ 元'), '').trim();
      final String note = penalty > 0
          ? <String>[
              oldNote,
              '逾期 $days 天罚息+复利 ${_s(penalty)} 元',
            ].where((String s) => s.isNotEmpty).join('；')
          : oldNote;
      await dao.update(txn, repayTable, _int(row['id']), <String, Object?>{
        'state': 'overdue',
        'penalty_amount': _s(penalty),
        'note': note,
        'updated_at': now.millisecondsSinceEpoch,
      });
      changed++;
    }
    if (changed > 0) {
      await dao.update(txn, _main, liabilityId, <String, Object?>{
        'status': 'overdue',
        'total_loss': await recomputeTotalLossIn(
          txn, liabilityId: liabilityId, isInstallment: isInstallment),
        'updated_at': now.millisecondsSinceEpoch,
      });
    }
    return changed;
  }

  /// IF-Z21：总亏损累加（每次还款后全量重算，避免逐笔累加漂移）。
  /// 【所属模块】service/ledger · 债务统计写回
  /// 【实现功能】贷款总亏损 = 累计实还额 + 服务费 − 累计已还本金 + 未付逾期罚息，任意时点成立；分期沿用逐项累加（本轮不动）。
  /// 【使用限制】贷款侧的累计实还额 = opening_repaid_total + Σpaid.repaid_amount；累计已还本金 = opening_repaid_principal + Σpaid.principal_part。两者都由本方法在同一事务内从附表 + 期初快照现算，不另存累计列，避免双真源；每次还款写记录后重算，天然包含当次本金部分。主表只存结果、用户不手填；必须在事务内。
  /// 【入参与结果】收 txn / liabilityId / isInstallment；返回新的 total_loss 十进制字符串，必须 await。
  /// 【异常与调用方处理】DAO 异常上抛并回滚；调用方不得拿返回值写账户余额或支出统计。
  Future<String> recomputeTotalLossIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required bool isInstallment,
  }) async {
    final String repayTable = isInstallment ? _instRepay : _loanRepay;
    final List<Map<String, Object?>> rows = await txn.query(
      repayTable,
      where: 'liability_id = ? AND state = ?',
      whereArgs: <Object?>[liabilityId, 'paid'],
    );
    // 全程整数分：库里金额列都是 TEXT 十进制字符串，转成「分」再加减。
    // 旧写法用 double 累加（如 128.01 − 108.01 = 19.999999999999996），
    // 再经 _s 的 floor 截断就少一分，表现为「违约金 20 亏损只涨 19.99」。
    int totalCents = 0;
    if (isInstallment) {
      // 分期沿用逐项累加口径（Σinterest_part + fee + penalty_amount）。
      // 全额结清的 user 记录 repaid_amount 里还含当期手续费，换成
      // 「实还 − 本金」会多算一次 perTermFee，故不套新恒等式。
      for (final Map<String, Object?> r in rows) {
        totalCents += _cents(r['interest_part']) +
            _cents(r['fee']) +
            _cents(r['penalty_amount']);
      }
    } else {
      // 贷款：总亏损 = 累计实还额 + 服务费 − 累计已还本金，任意时点成立。
      // 累计两值从附表 + 期初快照现算，不另存累计列；每次还款写记录后
      // 重算，天然包含当次还款中的本金部分。
      int repaidTotal = 0;
      int repaidPrincipal = 0;
      for (final Map<String, Object?> r in rows) {
        repaidTotal += _cents(r['repaid_amount']);
        repaidPrincipal += _cents(r['principal_part']);
      }
      final Map<String, Object?>? sub = (await txn.query(
        _loanSub, where: 'liability_id = ?', whereArgs: <Object?>[liabilityId],
        limit: 1)).firstOrNull;
      int feeCents = 0;
      if (sub != null) {
        // 「实际使用额」取合同本金，不是实际到账（后者已扣服务费）；
        // 期初差 = 上线前已付的利息 + 费用，正是这块债的历史亏损。
        repaidTotal += _cents(sub['opening_repaid_total']);
        repaidPrincipal += _cents(sub['opening_repaid_principal']);
        feeCents = _cents(sub['service_fee']);
      }
      totalCents = repaidTotal + feeCents - repaidPrincipal;
    }
    // 逾期罚息已经实际发生但尚未支付，单独计入「一共多付了多少钱」；
    // 记录还完后会变成 paid，罚息已在上面累加过，不会双计。
    final List<Map<String, Object?>> overdue = await txn.query(
      repayTable,
      where: 'liability_id = ? AND state = ?',
      whereArgs: <Object?>[liabilityId, 'overdue'],
    );
    for (final Map<String, Object?> r in overdue) {
      totalCents += _cents(r['penalty_amount']);
    }
    return _formatCents(totalCents < 0 ? 0 : totalCents);
  }

  /// IF-Z22：抵押状态同步（负债侧触发，IF-Z09 同一接口）。
  /// 【所属模块】service/asset · 抵押状态
  /// 【实现功能】在新增抵押债务或任一抵押贷款结清时，按「未结清且未软删」重算该资产 mortgage_state 为已抵押 / 正常。
  /// 【使用限制】与资产侧 IF-Z09 同一接口；不存顺位、不建多押列表；判定不按打开页面时点漂移；必须与债务动作同事务。
  /// 【入参与结果】收 txn / assetId；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】DAO 异常上抛并与债务动作一并回滚；调用方自行 try/catch 保持旧状态。
  Future<void> syncMortgageStateIn(
    DatabaseExecutor txn, {
    required int assetId,
  }) async {
    final List<Map<String, Object?>> live = await txn.query(
      _loanSub,
      columns: <String>['liability_id'],
      where: 'link_asset_id = ? AND has_collateral = 1',
      whereArgs: <Object?>[assetId],
    );
    bool mortgaged = false;
    for (final Map<String, Object?> r in live) {
      final Map<String, Object?>? m = (await txn.query(
        _main,
        columns: <String>['status', 'deleted_at'],
        where: 'id = ?',
        whereArgs: <Object?>[r['liability_id']],
        limit: 1,
      )).firstOrNull;
      if (m == null) continue;
      if (m['deleted_at'] != null) continue;
      if ((m['status'] ?? '').toString() == 'settled') continue;
      mortgaged = true;
      break;
    }
    final int now = DateTime.now().millisecondsSinceEpoch;
    for (final String t in <String>['az_asset_property', 'az_asset_vehicle']) {
      final List<Map<String, Object?>> rows = await txn.query(
        t,
        columns: <String>['id'],
        where: 'asset_id = ?',
        whereArgs: <Object?>[assetId],
        limit: 1,
      );
      final int? subId = rows.firstOrNull?['id'] as int?;
      if (subId == null) continue;
      await dao.update(txn, t, subId, <String, Object?>{
        'mortgage_state': mortgaged ? 'mortgaged' : 'unmortgaged',
        'updated_at': now,
      });
    }
  }

  /// IF-Z23：还款账户回落（附表 → 主表）。
  /// 【所属模块】service/ledger · 还款账户绑定
  /// 【实现功能】优先取调用方指定的账户，未指定则回落主表 link_account_id；账户不存在时抛错提示重新关联，不自动清空。
  /// 【使用限制】主表 link_account_id、次表 mount_creditcard_id、附表 repay_account_id 三者方向不同不可混用；跨类统计一律取 accounts.id。
  /// 【入参与结果】收 txn / liabilityId / preferred；返回生效账户 id，必须 await。
  /// 【异常与调用方处理】账户未绑定或不存在的抛 ArgumentError / StateError；调用方自行 try/catch 提示用户重新关联。
  Future<int> resolveRepayAccountIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    int? preferred,
  }) async {
    int id = preferred ?? 0;
    if (id <= 0) {
      final Map<String, Object?>? main = (await txn.query(
        _main, where: 'id = ?', whereArgs: <Object?>[liabilityId], limit: 1))
          .firstOrNull;
      id = _int(main?['link_account_id']);
    }
    if (id <= 0) {
      throw StateError('这笔债没有绑定还款账户，请在还款弹层选择付款账户');
    }
    final List<Map<String, Object?>> rows = await txn.query(
      'accounts',
      columns: <String>['id', 'kind'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('还款账户已删除，请重新关联');
    // 信用卡的「出账」是增加已用额度，拿它做贷款扣款会把余额写反（IF-Z23）。
    if ((rows.first['kind'] ?? '').toString() == 'credit') {
      throw ArgumentError('还款账户不能是信用卡，请选流动资金 / 其他资金账户');
    }
    return id;
  }

  /// 【所属模块】service/ledger · 还款计划
  /// 【实现功能】贷款提前还款后重算当前 pending 的本金 / 利息 / 手续费，不生成下期、不改 paid_terms；与生成计划 / 撤回恢复共用 `_periodAt`。
  /// 【使用限制】只服务贷款侧；只修改 state 为 pending / overdue 的那一条；金额向下取整到分；必须在事务内。分期只走提前还清，无此重算时机。
  /// 【入参与结果】收 txn / liabilityId / 附表名 / 次表 / 新剩余本金；返回 `Future<void>`。
  /// 【异常与调用方处理】DAO 异常上抛并回滚；无 pending 时静默返回。
  Future<void> _recurrentPending(
    DatabaseExecutor txn,
    int liabilityId,
    String table,
    Map<String, Object?> sub,
    double remaining,
  ) async {
    final List<Map<String, Object?>> rows = await txn.query(
      table,
      where: 'liability_id = ? AND state IN (?, ?)',
      whereArgs: <Object?>[liabilityId, 'pending', 'overdue'],
      orderBy: 'term_no ASC',
      limit: 1,
    );
    final Map<String, Object?>? row = rows.firstOrNull;
    if (row == null) return;
    final int terms = _int(sub['total_terms']);
    // 必须与「生成计划 generateNextPendingIn / 撤回恢复」同源：
    // 按 repay_method 分等额本息年金 / 等额本金 / 先息后本，
    // 不能用「remaining / rest」一套等额本金公式覆盖全部形态。
    final _Period p = _periodAt(
      sub,
      isInstallment: false,
      remaining: remaining,
      termNo: _int(row['term_no']),
      totalTerms: terms,
    );
    await dao.update(txn, table, _int(row['id']), <String, Object?>{
      'principal_part': _s(p.principal),
      'interest_part': _s(p.interest),
      'fee': _s(p.fee),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】按 id 取一行，供生成下一条后判断是否逾期。
  /// 【使用限制】只读；表名必须来自 AzSchema 白名单。
  /// 【入参与结果】收 txn / table / id；返回行 Map，缺失返回空 Map。
  /// 【异常与调用方处理】查询异常上抛；调用方自行 try/catch。
  Future<Map<String, Object?>> _rowById(
      DatabaseExecutor txn, String table, int id) async {
    final List<Map<String, Object?>> rows = await txn.query(
      table, where: 'id = ?', whereArgs: <Object?>[id], limit: 1);
    return rows.firstOrNull ?? <String, Object?>{};
  }

  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】判断一条待还记录是否已过应还日且仍未还。
  /// 【使用限制】只读；状态不在 pending / overdue 时不算逾期。
  /// 【入参与结果】收行 Map；返回 bool。
  /// 【异常与调用方处理】不抛异常；due_at 缺失按不逾期处理。
  bool _isOverdue(Map<String, Object?> row) {
    final int due = _int(row['due_at']);
    if (due <= 0) return false;
    return DateTime.fromMillisecondsSinceEpoch(due).isBefore(DateTime.now()) &&
        ((row['state'] ?? '').toString() == 'pending' ||
            (row['state'] ?? '').toString() == 'overdue');
  }

  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】统一补留痕三件套（created_at / updated_at / revision）。
  /// 【使用限制】只用于 insert 前；不修改入参。
  /// 【入参与结果】无入参；返回新 Map。
  /// 【异常与调用方处理】不抛异常。
  Map<String, Object?> _stamp() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    return <String, Object?>{
      'created_at': now,
      'updated_at': now,
      'revision': 1,
    };
  }

  // ── 纯计算：金额 / 期利率 / 到期日 ───────────────────────────────

  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】把 TEXT / num 金额解析成 double，非法按 0。
  /// 【使用限制】只用于读库值；不用于回写。
  /// 【入参与结果】收任意值；返回 double。
  /// 【异常与调用方处理】不抛异常。
  static double _num(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim()) ?? 0;
  }

  static int _int(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().trim()) ?? 0;
  }

  static int? _nullableInt(Object? v) {
    final int i = _int(v);
    return i > 0 ? i : null;
  }

  static double _rate(Object? v) {
    final double r = _num(v);
    return r < 0 ? 0 : r;
  }

  /// 向下取整到分（L2：尾差全放末期）。
  /// 本次可能要缴纳的违约金「参考值」，**仅用于弹层展示**。
  ///
  /// 推导（A = 本次实还扣除本期后的余额，r = 登记费率，P = 实际还本金，F = 违约金）：
  ///   A = P + F，且 F = P × r  ⇒  P = A / (1 + r)，F = r × A / (1 + r)。
  /// 所以参考值只能由 A 与 r 决定，**绝不扣掉用户已填的违约金再乘费率**
  /// （那是「用扣掉违约金后的净额反推违约金」的自指循环）。
  /// 刻意不放进写库路径：违约金输入默认 0、留空按 0，参考值只给用户看，
  /// 由用户决定是否按合同改成实际金额；把它当默认值会让估算结果冒充事实。
  /// 【所属模块】service/ledger · 债务统计写回
  /// 【实现功能】按 A 与费率反推违约金候选值供界面展示，向下截断到分。
  /// 【使用限制】纯函数、只供展示；A 应为非负余额；不判断免收条件 / 年限分档 / 计费基数；**禁止用作写库默认值、扣除推导或任何实际可用值**，是否采用由用户填进输入框决定。
  /// 【入参与结果】收 prepayPrincipal(A) / rate(r)；返回 double 元。
  /// 【异常与调用方处理】不抛异常；rate <= 0 或 A <= 0 返回 0。
  /// 一条待还计划的「当期应还合计」：本金 + 利息 + 本期费用 + 罚费合计。
  /// 【所属模块】service/ledger · 还款计划口径
  /// 【实现功能】从还款附表一行读出四项金额相加；要-13 规定当期增量只从负债侧待还记录取，账户侧只有累计量查不出本期增量。
  /// 【使用限制】纯函数、只读一行，不写库；`penalty_amount` 必须计入——漏掉会让逾期罚息在「提前还款 + 先还本期」里被当成冲本金，并随 cancelled 计划蒸发。
  /// 【入参与结果】收还款附表一行 Map；返回 double 元。
  /// 【异常与调用方处理】不抛异常；缺失或非法列按 0，与 `_num` 容错一致。
  static double dueTotalOf(Map<String, Object?> plan) =>
      _num(plan['principal_part']) +
      _num(plan['interest_part']) +
      _num(plan['fee']) +
      _num(plan['penalty_amount']);

  static double penaltyEstimate(double prepayPrincipal, double rate) {
    if (rate <= 0 || prepayPrincipal <= 0) return 0;
    return _floor2(prepayPrincipal * rate / (1 + rate));
  }

  static double _floor2(double v) {
    // (v * 100) 在 IEEE754 下可能比十进制字面量差一丝（4.35 * 100 =
    // 434.99999999999994），直接 floor 会白吃掉一分。加 1e-6 分只吸收
    // 浮点噪声，不改「计算中间量向下截断到分」的语义：1.005 仍截成 1.00。
    return (v * 100 + 1e-6).floorToDouble() / 100;
  }

  /// 库内金额值 → 整数分；非法格式按 0，与旧 `_num` 的容错一致。
  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】TEXT 十进制字符串走 Money.parse，num 走 Money.centsOf，统一成「分」。
  /// 【使用限制】只读库内金额列；不用于利率 / 比例 / 数量；非法格式静默按 0 保持旧行为。
  /// 【入参与结果】收任意值；返回 int 分。
  /// 【异常与调用方处理】num 为 NaN / 无穷 / 超上限时由 MoneyGuard 抛 ArgumentError。
  static int _cents(Object? v) {
    if (v == null) return 0;
    if (v is num) return Money.centsOf(v);
    final String s = v.toString().trim();
    return Money.isValid(s) ? Money.parse(s) : 0;
  }

  /// 整数分 → 两位小数十进制字符串（纯整数拼接，不经过 double）。
  /// 【所属模块】service/ledger · 内部工具
  /// 【实现功能】把分格式化成写库用的 `x.xx`，与 `Money.format` 口径一致但保留两位小数。
  /// 【使用限制】只收整数分；负数先由调用方处理；不用于展示层文案。
  /// 【入参与结果】收 int 分；返回 String。
  /// 【异常与调用方处理】不抛异常。
  static String _formatCents(int cents) {
    final int v = cents < 0 ? -cents : cents;
    final String body = '${v ~/ 100}.${(v % 100).toString().padLeft(2, '0')}';
    return cents < 0 ? '-$body' : body;
  }

  /// 写库金额统一出口：按十进制字面量四舍五入到分，再纯整数格式化。
  /// 旧写法 `_floor2(...).toStringAsFixed(2)` 会把 double 累加噪声
  /// （19.999999999999996）向下截成 19.99；这里按账面字面量归位成 20.00。
  static String _s(double v) =>
      _formatCents(Money.parse(Money.fromYuan(v < 0 ? 0 : v)));

  /// 期利率：日 = 年/365、周 = 日×7、月 /12、季 /4、年原值。
  static double _periodRate(double annual, String unit) {
    final double daily = annual / 365;
    return switch (unit) {
      'day' => daily,
      'week' => daily * 7,
      'month' => annual / 12,
      'quarter' => annual / 4,
      _ => annual,
    };
  }

  /// 第 1 期本息（按草案四种公式，尾差放末期）。
  static _Period _firstPeriod(Map<String, Object?> sub,
      {required bool isInstallment}) {
    if (isInstallment) {
      // 首期与后续各期同走 _periodAt：分期只有一套等本等费公式。
      return _periodAt(sub,
          isInstallment: true,
          remaining: _num(sub['remaining_principal']) > 0
              ? _num(sub['remaining_principal'])
              : _num(sub['installment_amount']),
          termNo: 1,
          totalTerms: _int(sub['total_terms']));
    }
    return _periodAt(sub,
        isInstallment: false,
        remaining: _num(sub['remaining_principal']) > 0
            ? _num(sub['remaining_principal'])
            : _num(sub['loan_amount']),
        termNo: _int(sub['opening_paid_terms']) + 1,
        totalTerms: _int(sub['total_terms']));
  }

  /// 第 termNo 期本息。等额本金 / 等额本息 / 先息后本分别按公式算，
  /// 末期把尾差补齐、使 remaining_after 强制归零。
  /// 补录后一切按剩余期数 `totalTerms - opening_paid_terms` 计算：
  /// 年金系数、等额本金的分母、末期尾差判定都不能再用合同总期数。
  static _Period _periodAt(
    Map<String, Object?> sub, {
    required bool isInstallment,
    required double remaining,
    required int termNo,
    required int totalTerms,
  }) {
    if (isInstallment) {
      // 国内信用卡 / 消费分期的真实账单是「等本等费」：
      // 每期本金 = 分期总额 / 总期数（固定），
      // 每期利息 / 手续费 = 分期总额 × 对应费率（固定），
      // 都不随剩余本金递减（中信 / 兴业 / 招行 / 浦发 / 中行条款同此口径）。
      // 末期用 remaining 补齐累计尾差，保证 remaining_after 强制归零。
      final double amount = _num(sub['installment_amount']);
      final double principal =
          termNo == totalTerms ? remaining : _floor2(amount / totalTerms);
      final double interest = _floor2(amount * _rate(sub['annual_rate']) / 12);
      final double fee = _floor2(amount * _rate(sub['per_term_fee_rate']));
      return _Period(principal, interest, fee);
    }
    final String method = (sub['repay_method'] ?? '').toString();
    final String unit = (sub['term_unit'] ?? 'month').toString();
    final double annual = _rate(sub['annual_rate']);
    final double r = _periodRate(annual, unit);
    // 补录后合同总期数不能当剩余期数用：年金系数、等额本金分母、末期
    // 尾差都必须在剩余期内计算。termNo 是绝对期号，k 是剩余期内第几期。
    final int opening = _int(sub['opening_paid_terms']);
    final int rawN = totalTerms > 0 ? totalTerms - opening : 1;
    final int n = rawN > 0 ? rawN : 1;
    final int k = termNo - opening;
    final double p = remaining;
    switch (method) {
      case 'equal_installment':
        final double factor = r <= 0 ? 1 / n : r * _pow(1 + r, n) / (_pow(1 + r, n) - 1);
        final double monthly = _floor2(p * factor);
        final double interest = _floor2(p * r);
        final double principal = k == n ? p : _floor2(monthly - interest);
        return _Period(principal < 0 ? 0 : principal, interest, 0);
      case 'interest_first':
        return _Period(k == n ? p : 0, _floor2(p * r), 0);
      case 'equal_principal':
      default:
        final double principal =
            k == n ? p : _floor2(p / (n - k + 1));
        return _Period(principal, _floor2(p * r), 0);
    }
  }

  static double _pow(double base, int n) {
    double out = 1;
    for (int i = 0; i < n; i++) {
      out *= base;
    }
    return out;
  }

  /// L3 首期后延：月/季/年取起始日之后的**第二个**日历还款日
  /// （1 月 28 日放款、每月 15 日还款 → 第一条 2/15~3/15）；
  /// day 就是起始日 +1 天、week 就是下一个周六，不再二次后延。
  static DateTime _firstDue(DateTime start, String unit, int day) {
    if (unit == 'day' || unit == 'week') return _nextDue(start, unit, day);
    final DateTime first = _nextDue(start, unit, day);
    return _nextDue(first, unit, day);
  }

  /// 下一条 due_at = 上一条 due_at + 一个完整周期。
  /// 下一条 due_at = 网格上「每 step 个月的第 day 天」中严格晚于 [from] 的第一天。
  ///
  /// 不能无条件往后推一个周期：放款日 1/1、每月 15 日还款时，1/15 本身
  /// 就是一个还款日，第一条应是 2/15；旧写法直接 +1 月得到 2/15，再被
  /// `_firstDue` 二次后延成 3/15，整条计划顺延一个月。
  static DateTime _nextDue(DateTime from, String unit, int day) {
    switch (unit) {
      case 'day':
        return from.add(const Duration(days: 1));
      case 'week':
        int add = (DateTime.saturday - from.weekday) % 7;
        if (add == 0) add = 7;
        return DateTime(from.year, from.month, from.day + add);
      case 'month':
        return _nextOnGrid(from, day, 1);
      case 'quarter':
        return _nextOnGrid(from, day, 3);
      case 'year':
        return _nextOnGrid(from, day, 12);
      default:
        return _nextOnGrid(from, day, 1);
    }
  }

  /// 下一个落在「每 [step] 个月的第 [day] 天」网格上、且严格晚于 [from] 的日期。
  ///
  /// 同月但仍早于 [from] 的日期可以取（1/1 放款、15 日还款 → 1/15）；
  /// 恰好等于 [from] 要顺延一个周期，否则会在原地踏步。
  /// 月底放款按当月最大天数钳位，钳位后若仍不晚于 [from] 继续顺延。
  static DateTime _nextOnGrid(DateTime from, int day, int step) {
    DateTime candidate = _atDay(from, day);
    while (!candidate.isAfter(from)) {
      candidate = _atDay(_addMonths(candidate, step), day);
    }
    return candidate;
  }

  /// end_date = 起始日 + 总期 × 单位（与首期后延保持同一套推算）。
  static DateTime _lastDue(DateTime start, String unit, int terms, int day) {
    DateTime due = _firstDue(start, unit, day);
    for (int i = 1; i < terms; i++) {
      due = _nextDue(due, unit, day);
    }
    return due;
  }

  static DateTime _addMonths(DateTime d, int n) {
    final int total = d.year * 12 + (d.month - 1) + n;
    final int y = total ~/ 12;
    final int m = total % 12 + 1;
    final int last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  static DateTime _atDay(DateTime d, int day) {
    if (day <= 0) return d;
    final int last = DateTime(d.year, d.month + 1, 0).day;
    return DateTime(d.year, d.month, day > last ? last : day);
  }
}

/// 一期金额（本金 / 利息 / 手续费），纯内存值对象。
/// 【所属模块】service/ledger · 内部值对象
/// 【实现功能】承载软件算好的一期三项金额，供写还款附表时展开。
/// 【使用限制】不可变；单位元；不持有 BuildContext、不写库。
/// 【入参与结果】构造收 principal / interest / fee；消费方只读字段。
/// 【异常与调用方处理】不抛异常；调用方负责向下取整与写回 TEXT。
class _Period {
  const _Period(this.principal, this.interest, this.fee);

  final double principal;
  final double interest;
  final double fee;
}
