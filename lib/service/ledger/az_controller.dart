import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:yuan/database/account/account_db.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_dao.dart';
import 'package:yuan/database/ledger/az_math.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/account/account_ledger.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/service/core/entity_registry.dart';
import 'package:yuan/service/core/lifecycle_service.dart';
import 'package:yuan/service/core/uniqueness_service.dart';
import 'package:yuan/service/core/unit_of_work.dart';
import 'package:yuan/service/ledger/az_asset_loan_service.dart';
import 'package:yuan/service/ledger/az_other_invest_service.dart';
import 'package:yuan/service/ledger/az_liability_service.dart';

/// 资债共享账本：持有 AzData 快照，页面 watch 它自动重建。
/// 【所属模块】service/ledger · 资债共享账本
/// 【实现功能】从 AzDao 一次性加载 32 张表快照并按类型组聚合，写操作提交后由 load() 整体替换并通知页面。
/// 【使用限制】只持有内存快照，不缓存 db 写结果；页面不得直接改 data；刷新必须整份替换，不就地改 List。
/// 【入参与结果】构造收 Database 与 AzDao；load() 返回 `Future<void>` 必须 await；data / today / assetGroups / liabilityGroups 只读。
/// 【异常与调用方处理】load() 的读库异常原样上抛，调用方需自行 try/catch 并保留旧快照、展示错误态；不得吞异常后标成「已加载」。
class AzController extends ChangeNotifier {
  AzController(this.db, this.dao);

  final Database db;
  final AzDao dao;

  AzData _data = AzData.empty(DateTime.now());
  bool _loaded = false;

  /// 【所属模块】service/ledger · 资债共享账本
  /// 【实现功能】返回当前资债快照；未加载时返回空快照而非 null。
  /// 【使用限制】只读；页面应 watch 本 Controller，不要保存 data 副本。
  /// 【入参与结果】无入参；返回 AzData。
  /// 【异常与调用方处理】不抛异常；调用方按 loaded 判断是否展示加载态。
  AzData get data => _data;

  /// 【所属模块】service/ledger · 资债共享账本
  /// 【实现功能】返回快照生成时间，供「价待更新」一类时间判断。
  /// 【使用限制】只读；取的是读库那一刻，不是实时时钟。
  /// 【入参与结果】无入参；返回 DateTime。
  /// 【异常与调用方处理】不抛异常；调用方自行处理时区。
  DateTime get today => _data.today;

  /// 【所属模块】service/ledger · 资债共享账本
  /// 【实现功能】标记是否已完成首次加载，避免页面把空快照当真实空数据。
  /// 【使用限制】只读；由 load() 置 true，失败不置。
  /// 【入参与结果】无入参；返回 bool。
  /// 【异常与调用方处理】不抛异常；调用方按 false 展示加载态。
  bool get loaded => _loaded;

  /// 【所属模块】service/ledger · 资债共享账本
  /// 【实现功能】按类型组整理资产侧 / 负债侧的展示数据。
  /// 【使用限制】只读派生，不缓存；每次 build 重算，数据量为本模块记录数，无性能问题。
  /// 【入参与结果】无入参；返回 `List<AzGroupStat>`。
  /// 【异常与调用方处理】不抛异常；空组由调用方渲染空态。
  List<AzGroupStat> get assetGroups => AzMath.groupStats(_data, 'asset');
  List<AzGroupStat> get liabilityGroups => AzMath.groupStats(_data, 'liability');

  /// 【所属模块】service/ledger · 资债共享账本
  /// 【实现功能】一次性读库刷新整份快照并 notifyListeners；写操作的 afterCommit 统一挂这个方法。
  /// 【使用限制】不得在 UnitOfWork.run 的 body 内调用（会读到未提交数据）；只能在事务提交后的 afterCommit 里执行。
  /// 【入参与结果】无入参；返回 `Future<void>`，调用方必须 await。
  /// 【异常与调用方处理】读库异常上抛且不改旧快照、不通知；调用方需自行 try/catch 提示用户并保持旧值。
  Future<void> load() async {
    final AzData fresh = await dao.loadAll(db);
    _data = fresh;
    _loaded = true;
    notifyListeners();
  }
}

/// 资债写入口：所有写动作经 UnitOfWork.run 编排，主表 + 次表同事务。
/// 【所属模块】service/ledger · 资债写入口
/// 【实现功能】新增 / 修改 / 删除一条资产或负债，主表与对应次表在唯一事务里一起写；支持 chargeAccount 类型的新增同事务写账户出账；还款动作提供 markRepayPaidIn 供跨模块编排服务调用。
/// 【使用限制】页面不得直接调 AzDao 写方法；所有写必须经本类并放进 UnitOfWork.run；不得自建事务、不得在事务 body 内调 AzController.load。
/// 【入参与结果】构造收 db / dao / catalog / uow / lifecycle / uniqueness / 可选 ledger / credit / refreshAccounts（装配点各建一份实例）；createEntry 收类型、两份字段 Map 与可选 debitFromAccount，返回新主表 id；removeEntry / setAssetArchived / setLiabilityArchived 返回 `Future<void>`。
/// 【异常与调用方处理】类型未登记抛 ArgumentError；股票 / 基金同编码与挂卡分期超额抛 StateError / ArgumentError；任一 SQL 失败整体回滚并原样上抛；调用方必须自行 try/catch 提示用户并保持旧快照。
class AzWriteController {
  AzWriteController(
    this.db,
    this.dao,
    this.catalog, {
    required this.uow,
    required this.lifecycle,
    required this.uniqueness,
    this.ledger,
    this.refreshAccounts,
    AzAssetLoanService? loanServiceIn,
    AzOtherInvestService? otherInvestIn,
    CreditCardAccountController? creditIn,
  })  : liability = AzLiabilityService(dao),
        credit = creditIn,
        loanService = loanServiceIn ??
            AzAssetLoanService(
              uow: uow,
              dao: dao,
              refresh: () => catalog.load(),
            ),
        otherInvest = otherInvestIn;

  final Database db;
  final AzDao dao;
  final AzController catalog;
  final UnitOfWork uow;
  final LifecycleService lifecycle;
  final UniquenessService uniqueness;

  /// 账户资金门面：新增资产选择「本次扣款」时，在同一个事务里写 asset_buy 出账。
  /// 装配点注入；页面不得直接调 AccountLedger，也不得分别调账户与资债两个接口。
  final AccountLedger? ledger;

  /// 信用卡方案 A 校验门面：登记挂卡分期前由同一个事务调 IF-A12，
  /// 不在本类复制三列读写与归零逻辑。
  final CreditCardAccountController? credit;

  /// 账户侧快照刷新：只在提交成功后执行，收被扣款账户 id（明细页会一并刷新）。
  final Future<void> Function(int accountId)? refreshAccounts;

  /// A6 其他投资交易服务：新建时同事务补齐已到期的收益周期记录。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】把「新增即生成收益周期」接到唯一新增入口，页面不另写一套生成逻辑。
  /// 【使用限制】可选注入；只在 spec.code='A6' 且事务内调用，不在提交后补写。
  /// 【入参与结果】装配点注入；消费方只读。
  /// 【异常与调用方处理】生成失败随新增事务整体回滚。
  final AzOtherInvestService? otherInvest;

  /// 负债侧功能接口（IF-Z13~Z23），只由本 Controller 与跨模块编排服务调用。
  final AzLiabilityService liability;

  /// A3「借出」收回接口（IF-Z06）；新建计息借款时由 createEntry 写第一条月息。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】持有 A3 收回服务实例，供新建动作在同一事务内生成第一条月息记录。
  /// 【使用限制】页面不直接调；装配点可注入同一实例供详情页读服务。
  /// 【入参与结果】由构造注入或自建，只读使用。
  /// 【异常与调用方处理】不抛异常。
  final AzAssetLoanService loanService;

  /// 按「新买入 / 历史补录」模式算股票 / 基金的成本价、份额与总成本。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】股票新买入 cost_price =（买入单价 × 数量 + 佣金）/ 数量；基金新买入份额 =（买入金额 − 买入金额 × 费率）/ 净值、cost_nav = 买入金额 / 份额；两者补录时当前价留空回落成本价，total_cost 按各自公式算；虚拟列在返回前删除。
  /// 【使用限制】只作用于登记了 buyMode 的类型；编辑时只重算 total_cost，不改当前价；数值校验失败抛错让整个事务回滚。
  /// 【入参与结果】收 spec / subValues / newBuy / 可选 existing 与 forEdit；返回补齐后的新 Map。
  /// 【异常与调用方处理】单价、数量、成本价、净值、金额 <= 0，佣金为负，费率 >= 100% 均抛 ArgumentError；不吞异常。
  Map<String, Object?> _applyBuyMode(
    AzTypeSpec spec,
    Map<String, Object?> sub, {
    required bool newBuy,
    AzRecord? existing,
    bool forEdit = false,
  }) {
    final AzTypePolicy? policy = AzTypePolicies.maybeOf(spec.code);
    final AzBuyModeSpec? buy = policy?.buyMode;
    // 虚拟列只参与公式，绝不能出现在 INSERT / UPDATE 里。
    final Map<String, Object?> cleaned = <String, Object?>{...sub};
    if (policy != null) {
      for (final AzFieldSpec f in policy.fields) {
        if (f.virtual) cleaned.remove(f.column);
      }
    }
    if (buy == null) return cleaned;
    // base 保留原始 sub（含虚拟列）供公式读取；写库用 cleaned。
    final Map<String, Object?> base = <String, Object?>{
      if (existing != null) ...existing.fields,
      ...sub,
    };
    final Map<String, Object?> out = <String, Object?>{...cleaned};

    if (buy.kind == AzBuyKind.fund) {
      final double nav = _asNum(base[buy.priceColumn]);
      if (nav <= 0) throw ArgumentError('买入净值必须大于 0');
      if (newBuy) {
        final double amount = _asNum(base[buy.amountColumn]);
        final double rate = _asNum(base[buy.rateColumn]);
        if (amount <= 0) throw ArgumentError('买入金额必须大于 0');
        if (rate < 0 || rate >= 1) {
          throw ArgumentError('买入费率须小于 100%');
        }
        // 手续费 = 买入金额 × 费率；份额 =（买入金额 − 手续费）/ 净值。
        // 成本净值 = 买入金额 / 份额（手续费摊入成本），总成本 = 买入金额。
        final double fee = amount * rate;
        final double qty = (amount - fee) / nav;
        if (qty <= 0) throw ArgumentError('买入金额扣完手续费后买不到份额');
        out[buy.quantityColumn] = qty;
        out[buy.costPriceColumn] = _numText(amount / qty, 6);
        out[buy.totalCostColumn] = _numText(amount, 2);
      } else {
        final double cost = _asNum(base[buy.costPriceColumn]);
        final double qty = _asNum(base[buy.quantityColumn]);
        if (cost <= 0) throw ArgumentError('成本净值必须大于 0');
        if (qty <= 0) throw ArgumentError('持有份额必须大于 0');
        final Object? current = base[buy.priceColumn];
        // 没填当前净值 → 用成本净值。基金 current_nav 是 NOT NULL，
        // 编辑时清空也必须回落，否则 CHECK 会拒绝整笔保存。
        if (current == null || current.toString().trim().isEmpty) {
          out[buy.priceColumn] = _numText(cost, 6);
        }
        out[buy.totalCostColumn] = _numText(cost * qty, 2);
      }
      return out;
    }

    // 股票：新买入 cost_price =（买入单价 × 数量 + 佣金）/ 数量；
    // 补录 current_price 留空回落 cost_price。
    final double qty = _asNum(base[buy.quantityColumn]);
    if (qty <= 0) throw ArgumentError('买入数量必须大于 0');
    if (newBuy) {
      final double price = _asNum(base[buy.priceColumn]);
      final double fee = _asNum(base[buy.feeColumn]);
      if (price <= 0) throw ArgumentError('买入单价必须大于 0');
      if (fee < 0) throw ArgumentError('佣金不能为负');
      final double total = price * qty + fee;
      out[buy.costPriceColumn] = _numText(total / qty, 6);
      out[buy.totalCostColumn] = _numText(total, 2);
    } else {
      final double cost = _asNum(base[buy.costPriceColumn]);
      if (cost <= 0) throw ArgumentError('成本单价必须大于 0');
      final Object? current = base[buy.priceColumn];
      if (!forEdit &&
          (current == null || current.toString().trim().isEmpty)) {
        out[buy.priceColumn] = _numText(cost, 6);
      }
      out[buy.totalCostColumn] = _numText(cost * qty, 2);
    }
    return out;
  }

  /// 定点小数文本：去掉尾部多余的 0，但保留成本价需要的精度。
  static String _numText(double v, int digits) {
    final String s = v.toStringAsFixed(digits);
    return s.contains('.')
        ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
        : s;
  }

  /// 按策略声明算出次表汇总列（如股票 / 基金的持仓成本）。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】以数据库现有行 + 本次提交值为基准，按 subComputed 的「两列相乘 + 若干列相加」算出目标列，编辑时同步重算。
  /// 【使用限制】只在写库前调用；multiply 与 add 的列必须来自同一次表；金额按两位小数 TEXT 写。
  /// 【入参与结果】收 spec / subValues / 可选 existing；返回补齐计算列的新 Map，不修改入参。
  /// 【异常与调用方处理】非数字按 0 计；不抛异常；缺列由 DDL DEFAULT 兜底。
  Map<String, Object?> _applyComputed(
    AzTypeSpec spec,
    Map<String, Object?> sub, {
    AzRecord? existing,
  }) {
    final AzTypePolicy? policy = AzTypePolicies.maybeOf(spec.code);
    if (policy == null || policy.subComputed.isEmpty) return sub;
    final Map<String, Object?> base = <String, Object?>{
      if (existing != null) ...existing.fields,
      ...sub,
    };
    final Map<String, Object?> out = <String, Object?>{...sub};
    for (final AzComputedSpec c in policy.subComputed) {
      double v = 1;
      for (final String k in c.multiply) {
        v *= _asNum(base[k]);
      }
      for (final String k in c.add) {
        v += _asNum(base[k]);
      }
      out[c.column] = v.toStringAsFixed(2);
    }
    return out;
  }

  /// 股票 / 基金：同类型 + 同代码只允许一条未删除记录（IF-Z10 / 要-14）。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】在事务内查该类型次表的 code，再回主表确认未软删；归档行提示可恢复，软删行不占位；excludeId 用于编辑排除自身。
  /// 【使用限制】必须在 uow.run 事务内、真正写库之前调用；只作用于 A4 / A5；页面即时提示另有内存快照版本，不替代本断言。
  /// 【入参与结果】收 txn / spec / 原始 code 值 / 可选 excludeId；返回 `Future<void>`，无异常即可写。
  /// 【异常与调用方处理】代码为空抛 ArgumentError；命中未归档抛 StateError「到该资产下再次买入」；命中归档抛 StateError「恢复后继续买入」；SQL 异常上抛并整体回滚。
  Future<void> _assertCodeUniqueIn(
    DatabaseExecutor txn,
    AzTypeSpec spec,
    Object? rawCode, {
    int? excludeId,
  }) async {
    if (AzTypePolicies.maybeOf(spec.code)?.codeUnique != true) return;
    final String code = (rawCode ?? '').toString().trim();
    if (code.isEmpty) throw ArgumentError('请填写代码');
    final List<Map<String, Object?>> subs = await txn.query(
      spec.subTable,
      columns: <String>['asset_id'],
      where: "TRIM(code) = ? AND code <> ''",
      whereArgs: <Object?>[code],
    );
    for (final Map<String, Object?> s in subs) {
      final int id = (s['asset_id'] as num?)?.toInt() ?? 0;
      if (id <= 0 || id == excludeId) continue;
      final List<Map<String, Object?>> mains = await txn.query(
        'az_assets',
        columns: <String>['name', 'archived'],
        where: 'id = ? AND asset_class = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[id, spec.code],
        limit: 1,
      );
      if (mains.isEmpty) continue;
      final String name = (mains.first['name'] as String?) ?? '该记录';
      if ((mains.first['archived'] as int? ?? 0) == 1) {
        throw StateError(
            '代码 $code 对应的「$name」已归档，可在首页「已归档资产」恢复后继续买入，不需要新增');
      }
      throw StateError(
          '代码 $code 已有「$name」，请到该资产下再次买入，不能用新增');
    }
  }

  static double _asNum(Object? v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim()) ?? 0;
  }

  /// 外键 id 列：表单可能给 int / num / 字符串，统一成 int，非法按 0。
  static int _asInt(Object? v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().trim()) ?? 0;
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】补系统列：主表补 book_id / 排序 / 归档，主表与次表都补留痕三件套；判别列与外键由调用方填入。
  /// 【使用限制】只在写库前调用；次表没有 book_id / sort_order / archived，必须传 isMain=false；金额列传 String，不在这里做类型转换。
  /// 【入参与结果】收 values 与 isMain；返回新 Map（不修改入参）。
  /// 【异常与调用方处理】不抛异常；调用方需自行保证键都在目标表 DDL 中。
  Map<String, Object?> _stamp(Map<String, Object?> values, {required bool isMain}) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    return <String, Object?>{
      ...values,
      if (isMain) 'book_id': 'default',
      'created_at': now,
      'updated_at': now,
      'revision': 1,
      if (isMain) 'sort_order': 0,
      if (isMain) 'archived': 0,
    };
  }

  /// 资产起始日期：没填 / 清空时回落创建当天（只取年月日）。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】新增与编辑共用同一份默认值口径，避免两处漂移。
  /// 【使用限制】只用于资产侧；返回值是当天 00:00 的毫秒时间戳。
  /// 【入参与结果】收表单原值；返回 int 毫秒。
  /// 【异常与调用方处理】不抛异常。
  int _assetStartMs(Object? raw) {
    if (raw is int && raw > 0) return raw;
    final DateTime today = DateTime.now();
    return DateTime(today.year, today.month, today.day)
        .millisecondsSinceEpoch;
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】新增一条资产 / 负债：同事务写主表 + 对应次表；资债两侧都不按名称查重，股票 / 基金按「同类型 + 同编码」查重；挂卡分期写负债侧之前先经 IF-A12 方案 A 校验并累加已办分期额；股票按「新买入 / 补录」模式算成本价与总成本并落一条买入批次；debitFromAccount=true 时再同事务写一条账户 asset_buy 出账流水（账户列可在主表或次表、种类按策略校验），提交后刷新两侧快照。
  /// 【使用限制】必须在 uow.run 内完成全部写；spec 必须来自 AzSchema；mainValues 的 name 必填；次表外键由本方法补，表单不得传；debitFromAccount 只允许 chargeAccount=true 的类型在新建时传 true，编辑不得重扣。
  /// 【入参与结果】收 spec / mainValues / subValues / 可选 debitFromAccount；返回 `Future<int>` 新主表 id，调用方必须 await；返回时事务已提交且两侧快照已刷新。
  /// 【异常与调用方处理】spec 未登记抛 ArgumentError；负债重名抛 ArgumentError、股票 / 基金同编码抛 StateError；扣款但没绑定账户 / 账户不是可用投资账户 / 金额<=0 抛 ArgumentError；任一步 SQL 失败整体回滚（主表、次表、账户流水一起撤销）；调用方需自行 try/catch 提示用户，不得用返回值跳转详情前不判异常。
  Future<int> createEntry(
    AzTypeSpec spec,
    Map<String, Object?> mainValues,
    Map<String, Object?> subValues, {
    bool debitFromAccount = false,
  }) async {
    final String table = spec.mainTable;
    final EntityKind kind =
        spec.side == 'asset' ? EntityKind.asset : EntityKind.liability;
    final String name = (mainValues['name'] ?? '').toString();
    int newId = -1;
    // 声明在事务外，afterCommit 才能拿到被扣款的账户 id 去刷新账户侧。
    int debitAccountId = 0;
    // 方案 A 累加了信用卡次表的本周期已办分期额，提交后要一起刷新账户侧。
    int installmentCardId = 0;
    await uow.run(
      (DatabaseExecutor txn) async {
        // 【查重口径】资债两侧都不按名称查重：同名的两套房、两笔「房贷」、
        // 以及「上一笔已归档、再建同名」都是合法事实；库层也不留名称唯一索引。
        // 只有股票 / 基金按「同类型 + 同编码」查重，见下方 _assertCodeUniqueIn。
        // 负债侧先做业务层校验与计算列补齐：实收金额、end_date、枚举、
        // 抵押必选、期数单位都在这里收口，写库前完成（IF-Z13 / IF-Z14）。
        Map<String, Object?> effMain = mainValues;
        Map<String, Object?> effSub = subValues;
        final bool isDebt = spec.side == 'liability';
        final bool isInstallment =
            isDebt && spec.subTable == 'az_liability_installment';
        if (isDebt) {
          final Map<String, Object?> normalized = isInstallment
              ? liability.normalizeInstallment(mainValues, subValues)
              : liability.normalizeLoan(mainValues, subValues);
          effMain = normalized['main']! as Map<String, Object?>;
          effSub = normalized['sub']! as Map<String, Object?>;
        }
        // 方案 A：挂卡分期在**写入负债侧之前**先判跨账单日归零，再校验
        // 本期可分期额并累加 period_installed_amount（IF-A12 / 契-9 / 枚-10）。
        // 与普通分期共用同一个 createEntry 入口，不另建写入口；不挂卡跳过。
        if (isInstallment) {
          final int cardId = _asInt(effSub['mount_creditcard_id']);
          if (cardId > 0) {
            installmentCardId = cardId;
            final CreditCardAccountController? cardService = credit;
            if (cardService == null) {
              throw StateError('信用卡方案 A 校验门面未装配，不能登记挂卡分期');
            }
            await cardService.validateInstallmentIn(
              txn,
              creditCardId: cardId,
              installmentAmount: _asNum(effSub['installment_amount']),
            );
          }
        }
        // 汇总列（基金持仓成本）与买入模式列（股票成本单价 / 总成本）都在
        // 落库前由策略声明算出；扣款金额读的就是这里算好的 total_cost。
        effSub = _applyComputed(spec, effSub);
        effSub = _applyBuyMode(spec, effSub, newBuy: debitFromAccount);
        // 股票 / 基金：同类型 + 同代码只允许存在一条未删除记录。
        // 归档行仍是有效记录，提示恢复；软删行不占位。
        await _assertCodeUniqueIn(txn, spec, effSub['code']);
        final Map<String, Object?> mainInput = <String, Object?>{
          ...effMain,
          spec.discriminatorColumn: spec.code,
        };
        // 表单里 link_account_id 是可选技术列，空值会被 _collect 转成 0；
        // 写 0 等于绑定一个不存在的账户，还款时反而会误导回落逻辑。留 NULL，
        // 由还款弹层当场选付款账户。
        if (mainInput['link_account_id'] == 0) {
          mainInput['link_account_id'] = null;
        }

        // 资产起始日期：表单没给（旧调用 / 清空）时回落创建当天；
        // 已有专属日期列的类型由它单向同步，表单只问一次、两处不漂移。
        int assetStartDate = 0;
        if (!isDebt) {
          assetStartDate = _assetStartMs(mainInput['start_date']);
          mainInput['start_date'] = assetStartDate;
          final AzTypePolicy? startDatePolicy =
              AzTypePolicies.maybeOf(spec.code);
          final List<String> mirrors =
              startDatePolicy?.startDateMirrors ?? const <String>[];
          if (mirrors.isNotEmpty) {
            effSub = <String, Object?>{...effSub};
            for (final String col in mirrors) {
              effSub[col] = assetStartDate;
            }
          }
        }

        // ── 新增股票「本次扣款」：先在同一事务内把扣款参数校验清楚 ──
        // 账户侧 asset_buy 是账户流水枚举里早就预留的类型（投资买入），
        // 此前资债新增资产从未调用，才出现「绑定了账户却不扣钱」。
        double debitAmount = 0;
        if (debitFromAccount) {
          final AzTypePolicy? policy = AzTypePolicies.maybeOf(spec.code);
          if (policy == null || !policy.chargeAccount) {
            throw ArgumentError('该类型不支持从账户扣款：${spec.code}');
          }
          if (ledger == null) {
            throw StateError('账户资金门面未装配，不能扣款');
          }
          // 扣款账户列多数在主表（link_account_id），A5 / A6 按草案 G7 用
          // 次表的「默认扣款账户」。两处都找一遍，页面不用区分。
          Object? rawAccount = mainInput[policy.debitAccountColumn];
          if (rawAccount == null || rawAccount == 0) {
            rawAccount = effSub[policy.debitAccountColumn];
          }
          final int accountId = rawAccount is int ? rawAccount : 0;
          if (accountId <= 0) {
            throw ArgumentError('选择扣款时请先绑定扣款账户');
          }
          debitAmount = _asNum(effSub[policy.debitAmountColumn]);
          if (debitAmount <= 0) {
            throw ArgumentError('扣款金额必须大于 0');
          }
          final List<Map<String, Object?>> rows = await txn.query(
            AccountDb.accountsTable,
            columns: <String>['kind', 'archived'],
            where: 'id = ? AND deleted_at IS NULL',
            whereArgs: <Object?>[accountId],
            limit: 1,
          );
          if (rows.isEmpty || (rows.first['archived'] as int? ?? 0) != 0) {
            throw ArgumentError('扣款账户不存在或已归档');
          }
          // 账户种类不写死：A4 必须是 K4 投资账户，其余按策略字段的
          // accountKinds（流动资金账户）。只认策略，不认类型 code。
          AzFieldSpec? accountField;
          for (final AzFieldSpec f in policy.fields) {
            if (f.column == policy.debitAccountColumn) {
              accountField = f;
              break;
            }
          }
          final String accountKind = (rows.first['kind'] as String?) ?? '';
          if (accountField != null &&
              accountField.accountKinds.isNotEmpty &&
              !accountField.accountKinds.contains(accountKind)) {
            throw ArgumentError('扣款账户类型不符合「${policy.label}」的要求');
          }
          debitAccountId = accountId;
        }

        final Map<String, Object?> main = _stamp(mainInput, isMain: true);
        newId = await dao.insert(txn, table, main);
        final String fk = spec.side == 'asset' ? 'asset_id' : 'liability_id';
        final int subId = await dao.insert(
          txn,
          spec.subTable,
          _stamp(<String, Object?>{...effSub, fk: newId}, isMain: false),
        );
        // 股票 / 基金两种新增模式都落一条买入批次，作为日后卖出分摊与
        // 红利税归属的消耗对象；补录批次费用为 0，新买入批次记实际费用。
        final AzTypePolicy? azPolicy = AzTypePolicies.maybeOf(spec.code);
        if (azPolicy?.buyMode != null) {
          final AzBuyModeSpec buy = azPolicy!.buyMode!;
          final bool isNewBuy = debitFromAccount;
          final int now = DateTime.now().millisecondsSinceEpoch;
          // 补录是历史买入：批次登记时间取用户填的入手日期，封闭期与
          // 红利税持股时长才按真实历史算；首次买入就是今天。
          final int batchAt = isNewBuy || assetStartDate <= 0
              ? now
              : assetStartDate;
          if (buy.kind == AzBuyKind.fund) {
            await dao.insert(
              txn,
              'az_asset_fund_buy',
              <String, Object?>{
                'asset_id': newId,
                'sub_asset_id': subId,
                'buy_nav': _numText(
                    _asNum(effSub[isNewBuy
                        ? buy.priceColumn
                        : buy.costPriceColumn]),
                    6),
                'buy_quantity': effSub[buy.quantityColumn],
                'buy_fee_rate': isNewBuy
                    ? (effSub[buy.rateColumn] ?? 0)
                    : 0,
                'debit_account_id': isNewBuy && debitAccountId > 0
                    ? debitAccountId
                    : null,
                'created_at': batchAt,
                'updated_at': batchAt,
                'revision': 1,
              },
            );
          } else {
            await dao.insert(
              txn,
              'az_asset_stock_buy',
              <String, Object?>{
                'asset_id': newId,
                'sub_asset_id': subId,
                'buy_price': _numText(
                    _asNum(effSub[isNewBuy
                        ? buy.priceColumn
                        : buy.costPriceColumn]),
                    6),
                'buy_quantity': effSub[buy.quantityColumn],
                'remaining_quantity': effSub[buy.quantityColumn],
                'buy_fee': isNewBuy
                    ? (effSub[buy.feeColumn] ?? '0')
                    : '0',
                'sell_state': 'unsold',
                'created_at': batchAt,
                'updated_at': batchAt,
                'revision': 1,
              },
            );
          }
        }
        // A3 计息借款：G9 只允许在「新建」这一时机写第一条月息，
        // 之后的每一条都由还款动作触发，不按月定时生成、不预排整年。
        if (spec.code == 'A3') {
          await loanService.createFirstInterestIn(
            txn,
            assetId: newId,
            subId: subId,
            sub: effSub,
          );
        }
        // A6 其他投资：按收益周期补齐「截至今天已到期」的收益记录，
        // 不预排未来周期；历史补录会从起始日一路补齐，不用用户逐期手填。
        if (spec.code == 'A6' && otherInvest != null) {
          await otherInvest!.syncIncomeIn(txn, newId);
        }
        if (isDebt) {
          // 运行时模型硬-1：只在「新建」这一时机生成第一条待还，禁止排满全部期数。
          await liability.createFirstPendingIn(
            txn,
            liabilityId: newId,
            subId: subId,
            isInstallment: isInstallment,
            sub: effSub,
            main: effMain,
          );
          // 新增时总亏损不能停在 DDL 默认的 0：期初已还总额 − 期初已还本金
          // 是上线前已经发生的利息 / 费用，加服务费即这笔债当前的亏损。
          // 与还款动作共用同一个 recomputeTotalLossIn，任意时点口径一致。
          await dao.update(txn, spec.mainTable, newId, <String, Object?>{
            'total_loss': await liability.recomputeTotalLossIn(
              txn,
              liabilityId: newId,
              isInstallment: isInstallment,
            ),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          });
          if (!isInstallment) {
            final int assetId = int.tryParse(
                    (effSub['link_asset_id'] ?? '').toString()) ??
                0;
            if (assetId > 0) {
              await liability.syncMortgageStateIn(txn, assetId: assetId);
            }
          }
        }
        // ③ 账户侧：与上面两步同一个事务。流水写失败 → 资产主表 / 次表一起回滚，
        //    绝不会出现「资产记上了但钱没扣」或反过来。
        if (debitFromAccount) {
          await ledger!.debit(
            txn,
            accountId: debitAccountId,
            amount: debitAmount,
            entryType: AccountEntryType.assetBuy,
            note: '买入「$name」· 按持仓成本扣款',
            refType: 'asset_buy',
            refId: newId,
          );
        }
      },
      afterCommit: () async {
        await catalog.load();
        if (debitFromAccount && refreshAccounts != null) {
          await refreshAccounts!(debitAccountId);
        }
        if (installmentCardId > 0 && refreshAccounts != null) {
          await refreshAccounts!(installmentCardId);
        }
      },
    );
    return newId;
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】修改一条主表记录（含对应次表），同事务提交后刷新。
  /// 【使用限制】id 必须 > 0；不得改判别列与主键；次表不存在时只更新主表。
  /// 【入参与结果】收 spec / id / mainValues / subValues；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】SQL 异常上抛并整体回滚；调用方需自行 try/catch 提示「保存未生效」。
  Future<void> updateEntry(
    AzTypeSpec spec,
    int id,
    Map<String, Object?> mainValues,
    Map<String, Object?> subValues,
  ) async {
    Map<String, Object?> effMain = mainValues;
    Map<String, Object?> effSub = subValues;
    // 期初快照写后只读：即使表单误带出这三列，编辑也不重写，
    // 否则 paid_terms / remaining_principal 不会跟着重算，形成双真源。
    if (spec.side == 'liability') {
      effSub = <String, Object?>{...subValues}
        ..removeWhere((String k, Object? _) => const <String>[
          'opening_paid_terms',
          'opening_repaid_total',
          'opening_repaid_principal',
        ].contains(k));
    }
    if (spec.side == 'asset' && mainValues.containsKey('start_date')) {
      final int startMs = _assetStartMs(mainValues['start_date']);
      effMain = <String, Object?>{...mainValues, 'start_date': startMs};
      final List<String> mirrors = AzTypePolicies.maybeOf(spec.code)
              ?.startDateMirrors ??
          const <String>[];
      if (mirrors.isNotEmpty) {
        effSub = <String, Object?>{...subValues};
        for (final String col in mirrors) {
          effSub[col] = startMs;
        }
      }
    }
    await uow.run(
      (DatabaseExecutor txn) async {
        if (effSub.containsKey('code')) {
          await _assertCodeUniqueIn(txn, spec, effSub['code'],
              excludeId: id);
        }
        await dao.update(txn, spec.mainTable, id,
            <String, Object?>{...effMain, 'updated_at': DateTime.now().millisecondsSinceEpoch});
        if (effSub.isNotEmpty) {
          final AzRecord? sub = catalog.data.subFor(id, spec.subTable);
          if (sub != null) {
            await dao.update(
              txn,
              spec.subTable,
              sub.id,
              <String, Object?>{
                ..._applyBuyMode(
                  spec,
                  _applyComputed(spec, effSub, existing: sub),
                  newBuy: false,
                  existing: sub,
                  forEdit: true,
                ),
                'updated_at': DateTime.now().millisecondsSinceEpoch,
              },
            );
            // 编辑时由「不计息」改为「计息」：补第一条月息，仍不预排整年。
            // 已有月息行不重建、不重算往期金额。
            if (spec.code == 'A3') {
              final List<Map<String, Object?>> interestRows =
                  await txn.query(
                'az_asset_loan_interest',
                columns: <String>['id'],
                where: 'asset_id = ?',
                whereArgs: <Object?>[id],
                limit: 1,
              );
              if (interestRows.isEmpty) {
                final List<Map<String, Object?>> fresh = await txn.query(
                  spec.subTable,
                  where: 'id = ?',
                  whereArgs: <Object?>[sub.id],
                  limit: 1,
                );
                if (fresh.isNotEmpty) {
                  await loanService.createFirstInterestIn(
                    txn,
                    assetId: id,
                    subId: sub.id,
                    sub: fresh.first,
                  );
                }
              }
            }
          }
        }
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】软删一条资产 / 负债，走 LifecycleService 唯一入口，同事务提交后刷新。
  /// 【使用限制】只允许主表两类实体；删除原因必填；软删后次表行保留，不物理删除。
  /// 【入参与结果】收 spec / id / reason；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】不支持的实体抛 ArgumentError；记录不存在由 LifecycleService 抛 StateError；调用方需自行 try/catch。
  Future<void> removeEntry(AzTypeSpec spec, int id, String reason) async {
    final EntityKind kind =
        spec.side == 'asset' ? EntityKind.asset : EntityKind.liability;
    await uow.run(
      (DatabaseExecutor txn) async {
        await lifecycle.softDelete(txn, kind, id, reason: reason);
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】切换资产归档标记，走 LifecycleService 唯一入口（负债侧走 setLiabilityArchived）。
  /// 【使用限制】仅资产主表；必须在事务内调用。
  /// 【入参与结果】收 id / archived；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】负债侧抛 ArgumentError；SQL 异常上抛并回滚；调用方需自行 try/catch。
  Future<void> setAssetArchived(int id, bool archived) async {
    await uow.run(
      (DatabaseExecutor txn) async {
        await lifecycle.setArchived(txn, EntityKind.asset, id, archived: archived);
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】切换负债归档标记，走 LifecycleService 唯一入口；与资产侧并列，不在本类里写表名 switch。
  /// 【使用限制】仅负债主表；归档只改主表标记与留痕，不碰次表、还款附表和账户流水，结清状态（settled）不受影响；必须在事务内调用。
  /// 【入参与结果】收 id / archived；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】不支持归档由 LifecycleService 抛 ArgumentError；SQL 异常上抛并回滚；调用方需自行 try/catch。
  Future<void> setLiabilityArchived(int id, bool archived) async {
    await uow.run(
      (DatabaseExecutor txn) async {
        await lifecycle.setArchived(txn, EntityKind.liability, id,
            archived: archived);
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】还款动作里的债务侧一步：把一条还款附表记录标记已还、写还后剩余本金与实还金额，并同步次表剩余本金。供 AzRepaymentService 与账户出账放在同一事务里调用。
  /// 【使用限制】必须由 AzRepaymentService 经 uow.run 调用，页面不得直调；本方法不自建事务、不写账户流水、不刷新快照。
  /// 【入参与结果】收 txn / repayTable / repayId / repaidAmount / remainingAfter（金额均为 String）；返回 `Future<void>`，必须 await。
  /// 【异常与调用方处理】非法表名由 AzDao 抛 ArgumentError；SQL 异常上抛并由外层事务整体回滚（账户出账一并撤销）；调用方需自行 try/catch 提示还款未生效。
  Future<void> markRepayPaidIn(
    DatabaseExecutor txn,
    String repayTable,
    int repayId, {
    required String repaidAmount,
    required String remainingAfter,
  }) async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await dao.update(txn, repayTable, repayId, <String, Object?>{
      'state': 'paid',
      'repaid_at': now,
      'repaid_amount': repaidAmount,
      'remaining_after': remainingAfter,
      'updated_at': now,
    });
  }

  /// IF-Z16 命名入口：把完整还款动作转给负债服务，供跨模块编排服务在同一事务里调用。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】转发到 AzLiabilityService.markPlanPaidIn，写回当期与次表、累加总亏损、生成下一条待还。
  /// 【使用限制】必须在 uow.run 事务内；页面不得直调；不得在此写账户流水或刷新快照。
  /// 【入参与结果】收 txn / liabilityId / planId / 实还金额 / 还款时间 / 还款账户 / 是否分期；返回 AzRepayOutcome，调用方必须 await。
  /// 【异常与调用方处理】参数与状态异常原样上抛由外层事务回滚；调用方自行 try/catch 提示「还款未生效」。
  Future<AzRepayOutcome> markPlanPaidIn(
    DatabaseExecutor txn, {
    required int liabilityId,
    required int planId,
    required double repaidAmount,
    required DateTime repaidAt,
    int? repayAccountId,
    double? fee,
    bool isInstallment = false,
  }) =>
      liability.markPlanPaidIn(
        txn,
        liabilityId: liabilityId,
        planId: planId,
        repaidAmount: repaidAmount,
        repaidAt: repaidAt,
        repayAccountId: repayAccountId,
        fee: fee,
        isInstallment: isInstallment,
      );

  /// 拖拽排序：与账户页 `AccountController.reorder` 走同一个 LifecycleService 唯一入口。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】把一侧（资产 / 负债）主表的完整有序 id 列表写回 sort_order，事务提交后刷新快照。
  /// 【使用限制】orderedIds 必须是该侧全部有效主表 id 且按目标顺序排列，缺一条就会把它的排序挤到末尾；必须在 uow.run 内执行；页面不得直调 DAO 或自建事务。
  /// 【入参与结果】收 side（asset / liability）与完整 orderedIds；返回 `Future<void>`，调用方必须 await。
  /// 【异常与调用方处理】side 非法抛 ArgumentError；不支持排序的实体由 LifecycleService 抛 ArgumentError；SQL 异常上抛并整体回滚；调用方需自行 try/catch 提示「排序未生效」。
  Future<void> reorderEntries(String side, List<int> orderedIds) async {
    if (side != 'asset' && side != 'liability') {
      throw ArgumentError('排序只支持 asset / liability：$side');
    }
    await uow.run(
      (DatabaseExecutor txn) async {
        await lifecycle.reorder(
          txn,
          side == 'asset' ? EntityKind.asset : EntityKind.liability,
          orderedIds: orderedIds,
        );
      },
      afterCommit: () => catalog.load(),
    );
  }

  /// IF-Z20：用户打开详情 / 执行还款前现算现标逾期（软件不打开不处理数据）。
  /// 【所属模块】service/ledger · 资债写入口
  /// 【实现功能】在唯一事务里扫描过 due_at 未还的期，标逾期、算罚息与复利、写回主表状态与总亏损，提交后刷新快照。
  /// 【使用限制】只在用户打开 / 操作时调用，不做定时跨天累计；不得在事务 body 内刷新快照。
  /// 【入参与结果】收 liabilityId / 是否分期；返回本次标逾期条数，调用方必须 await。
  /// 【异常与调用方处理】DAO 异常上抛并整体回滚；调用方自行 try/catch 保持旧状态。
  Future<int> scanOverdue(int liabilityId,
      {bool isInstallment = false}) async {
    int changed = 0;
    await uow.run(
      (DatabaseExecutor txn) async {
        changed = await liability.overdueScanIn(
          txn,
          liabilityId: liabilityId,
          now: DateTime.now(),
          isInstallment: isInstallment,
        );
      },
      afterCommit: () => catalog.load(),
    );
    return changed;
  }
}
