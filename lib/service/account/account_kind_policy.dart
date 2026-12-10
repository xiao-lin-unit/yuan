import 'package:yuan/database/account/account_record.dart';

/// 账户类别策略（Strategy）文件级说明。
///
/// 【所属模块】service/core · 账户类别策略（Strategy）
/// 【实现功能】按 [AccountKind] 分派「该类别的默认字段值、能做什么、转账方向与允许的对手类别、转账前校验」。
///   业务接口（`SavingsAccountController` 的 save / transfer、详情页入口、转账弹层）只调策略，
///   不写 `kind` 分叉判断；新增账户类别只在此登记一份策略。「同一接口 + 不同校验策略」可平移到
///   余额调整、绑定用途、还款等其它接口。
/// 【使用限制】纯 Dart，不 import screens / 不持有 BuildContext / 不碰 DB；策略不可变、无状态；
///   校验失败抛 ArgumentError / StateError 由调用方 try/catch 提示，策略本身不弹提示、不吞异常；
///   候选过滤只按 [AccountKind]，账户是否已软删 / 归档由调用方在取列表时先滤。
/// 【入参与结果】[AccountKindPolicies.of] 收 [AccountKind] 返回不可变策略；
///   [AccountKindPolicy.validateTransfer] 收转出 / 转入两条 [AccountRecord]，通过返回 void、不通过抛错；
///   [AccountKindPolicy.isLiquidDefault] / `transferOutLabel` 等为同步只读值。
/// 【异常与调用方处理】不支持转账的类别抛 StateError；两端相同、任一为信用卡、对手类别不在允许集合内
///   抛 ArgumentError。调用方应先用 `supportsTransfer` / `outgoingTargets` / `incomingSources` 生成候选，
///   提交前再调 `validateTransfer` 兜底；异常原样上抛并回滚事务，界面提示由调用方负责。
///
/// 转账方向。转出 = 当前账户固定为 `from`；转入 = 当前账户固定为 `to`。
enum AccountTransferDirection {
  /// 转入：默认转入账户是当前账户，不可修改，只选转出账户。
  inwards,

  /// 转出：默认转出账户是当前账户，不可修改，只选转入账户。
  outwards,
}

/// 账户类别策略的公共契约。四个 [AccountKind] 各一份实现，业务层只认这个接口。
///
/// 【所属模块】service/core · 账户类别策略（抽象契约）
/// 【实现功能】把「按账户类别而变」的规则收成一组只读属性 + 一个转账校验方法，供同一业务接口分派。
/// 【使用限制】实现类必须 const、无状态、不缓存账户记录；新增方法时四个实现全部补齐，禁止在实现类外写 `kind` switch。
/// 【入参与结果】只读属性同步返回；[validateTransfer] 收两条 [AccountRecord]，返回 void 或抛错。
/// 【异常与调用方处理】校验不通过抛 ArgumentError / StateError；调用方自行 try/catch 提示用户，不得吞异常后继续写库。
abstract class AccountKindPolicy {
  const AccountKindPolicy();

  /// `is_liquid` 的落库值。**四类都不可由用户修改**：K1 恒 true，K2/K3/K4 恒 false。
  bool get isLiquidDefault;

  /// 表单是否渲染「计入可用余额」开关。四类一律 false（不可修改）。
  bool get isLiquidEditable;

  /// 该类别是否可以发起 / 接收账户间转账。信用卡为 false（它的进出走还款）。
  bool get supportsTransfer;

  /// 详情页「转入」入口的标签。
  String get transferInLabel;

  /// 详情页「转出」入口的标签。K3 / K4 用「提现」更贴合业务。
  String get transferOutLabel;

  /// 从本类别**转出**时，允许转到哪些类别（不含自身由调用方排除）。
  Set<AccountKind> get outgoingTargets;

  /// **转入**本类别时，允许从哪些类别来（不含自身由调用方排除）。
  Set<AccountKind> get incomingSources;

  /// 转账前校验。同一接口 `AccountLedger.transfer` 之前调用，按类别分派不同规则。
  void validateTransfer({
    required AccountRecord from,
    required AccountRecord to,
  });
}

/// 四类共用的校验骨架：两端相同、信用卡、空记录三类通用拦截 + 方向白名单。
///
/// 【所属模块】service/core · 账户类别策略（共用骨架）
/// 【实现功能】执行所有类别都成立的转账前置校验，再按当前策略的方向白名单验证对手类别。
/// 【使用限制】仅供 [AccountKindPolicy] 实现类调用；业务层不得绕过它直接写判断。
/// 【入参与结果】from / to 必填；通过返回 void。
/// 【异常与调用方处理】两端相同抛 ArgumentError；任一端为信用卡或不支持转账抛 StateError；
///   对手类别不在白名单抛 ArgumentError（文案带类别中文名）。异常原样上抛，调用方负责提示与回滚。
mixin AccountTransferValidation on AccountKindPolicy {
  void _validateOrThrow({
    required AccountRecord from,
    required AccountRecord to,
  }) {
    final AccountKindPolicy fromPolicy = AccountKindPolicies.of(from.kind);
    final AccountKindPolicy toPolicy = AccountKindPolicies.of(to.kind);
    if (!fromPolicy.supportsTransfer || !toPolicy.supportsTransfer) {
      throw StateError('信用卡账户不参与账户转账，还款请使用还款功能');
    }
    if (from.id != null && from.id == to.id) {
      throw ArgumentError('转出账户与转入账户不能相同');
    }
    if (!fromPolicy.outgoingTargets.contains(to.kind)) {
      throw ArgumentError(
        '${accountKindLabel(from.kind)}只能${fromPolicy.transferOutLabel}到'
        '${fromPolicy.outgoingTargets.map(accountKindLabel).join('、')}账户',
      );
    }
    if (!toPolicy.incomingSources.contains(from.kind)) {
      throw ArgumentError(
        '${accountKindLabel(to.kind)}账户只接受来自'
        '${toPolicy.incomingSources.map(accountKindLabel).join('、')}账户的转入',
      );
    }
  }
}

/// 账户类别的中文短名（界面文案唯一真源）。
///
/// 【所属模块】service/core · 账户类别策略
/// 【实现功能】把 [AccountKind] 映射成界面用的中文短名，供转账说明与校验文案复用。
/// 【使用限制】纯函数、无副作用；不允许在页面里另写一份类别名映射。
/// 【入参与结果】收 [AccountKind] 同步返回 String。
/// 【异常与调用方处理】穷尽 switch，新增类别未补分支时编译期报错；不抛运行时异常。
String accountKindLabel(AccountKind kind) => switch (kind) {
      AccountKind.liquid => '储蓄',
      AccountKind.credit => '信用卡',
      AccountKind.restricted => '其他资金',
      AccountKind.investment => '投资',
    };


/// K1 流动资金账户：可转出到储蓄 / 其他资金 / 投资，也可接收这三类转入。
final class LiquidAccountPolicy extends AccountKindPolicy
    with AccountTransferValidation {
  /// 【所属模块】service/core · 账户类别策略（K1）
  /// 【实现功能】K1 策略：is_liquid 恒 true 不可改；转出 / 转入均开放 K1 / K3 / K4。
  /// 【使用限制】const 无状态；候选过滤与校验都只按 AccountKind，不读账户余额。
  /// 【入参与结果】由 AccountKindPolicies.of(AccountKind.liquid) 返回，同步只读。
  /// 【异常与调用方处理】validateTransfer 不通过抛 ArgumentError / StateError，调用方自行 try/catch 提示。
  const LiquidAccountPolicy();

  @override
  bool get isLiquidDefault => true;

  @override
  bool get isLiquidEditable => false;

  @override
  bool get supportsTransfer => true;

  @override
  String get transferInLabel => '转入';

  @override
  String get transferOutLabel => '转出';

  @override
  Set<AccountKind> get outgoingTargets => const <AccountKind>{
        AccountKind.liquid,
        AccountKind.restricted,
        AccountKind.investment,
      };

  @override
  Set<AccountKind> get incomingSources => const <AccountKind>{
        AccountKind.liquid,
        AccountKind.restricted,
        AccountKind.investment,
      };

  @override
  void validateTransfer({
    required AccountRecord from,
    required AccountRecord to,
  }) =>
      _validateOrThrow(from: from, to: to);
}

/// K2 信用卡账户：不参与转账，进出只走还款 / 消费。
final class CreditAccountPolicy extends AccountKindPolicy {
  /// 【所属模块】service/core · 账户类别策略（K2）
  /// 【实现功能】K2 策略：is_liquid 与 include_in_net_worth 恒 false、不参与账户转账。
  /// 【使用限制】详情页不得据本策略生成转账入口；validateTransfer 一律拒绝。
  /// 【入参与结果】由 AccountKindPolicies.of(AccountKind.credit) 返回，同步只读。
  /// 【异常与调用方处理】validateTransfer 恒抛 StateError，调用方需先判 supportsTransfer。
  const CreditAccountPolicy();

  @override
  bool get isLiquidDefault => false;

  @override
  bool get isLiquidEditable => false;

  @override
  bool get supportsTransfer => false;

  @override
  String get transferInLabel => '转入';

  @override
  String get transferOutLabel => '转出';

  @override
  Set<AccountKind> get outgoingTargets => const <AccountKind>{};

  @override
  Set<AccountKind> get incomingSources => const <AccountKind>{};

  @override
  void validateTransfer({
    required AccountRecord from,
    required AccountRecord to,
  }) =>
      throw StateError('信用卡账户不参与账户转账，还款请使用还款功能');
}

/// K3 其他资金账户：只能「提现」到储蓄，也只能从储蓄转入。
final class RestrictedAccountPolicy extends AccountKindPolicy
    with AccountTransferValidation {
  /// 【所属模块】service/core · 账户类别策略（K3）
  /// 【实现功能】K3 策略：is_liquid 恒 false 不可改；转出叫「提现」且只能到 K1，转入只能来自 K1。
  /// 【使用限制】const 无状态；「提现」只是 UI 标签，流水仍是 transfer_out / transfer_in 一对，不新增流水类型。
  /// 【入参与结果】由 AccountKindPolicies.of(AccountKind.restricted) 返回，同步只读。
  /// 【异常与调用方处理】validateTransfer 不通过抛 ArgumentError / StateError，调用方自行 try/catch 提示。
  const RestrictedAccountPolicy();

  @override
  bool get isLiquidDefault => false;

  @override
  bool get isLiquidEditable => false;

  @override
  bool get supportsTransfer => true;

  @override
  String get transferInLabel => '转入';

  @override
  String get transferOutLabel => '提现';

  @override
  Set<AccountKind> get outgoingTargets =>
      const <AccountKind>{AccountKind.liquid};

  @override
  Set<AccountKind> get incomingSources =>
      const <AccountKind>{AccountKind.liquid};

  @override
  void validateTransfer({
    required AccountRecord from,
    required AccountRecord to,
  }) =>
      _validateOrThrow(from: from, to: to);
}

/// K4 投资账户：只能「提现」到储蓄，也只能从储蓄转入。
final class InvestmentAccountPolicy extends AccountKindPolicy
    with AccountTransferValidation {
  /// 【所属模块】service/core · 账户类别策略（K4）
  /// 【实现功能】K4 策略：is_liquid 恒 false 不可改；转出叫「提现」且只能到 K1，转入只能来自 K1。
  /// 【使用限制】const 无状态；净转入额联动由 AccountLedger 的 append 同事务维护，策略不碰金额。
  /// 【入参与结果】由 AccountKindPolicies.of(AccountKind.investment) 返回，同步只读。
  /// 【异常与调用方处理】validateTransfer 不通过抛 ArgumentError / StateError，调用方自行 try/catch 提示。
  const InvestmentAccountPolicy();

  @override
  bool get isLiquidDefault => false;

  @override
  bool get isLiquidEditable => false;

  @override
  bool get supportsTransfer => true;

  @override
  String get transferInLabel => '转入';

  @override
  String get transferOutLabel => '提现';

  @override
  Set<AccountKind> get outgoingTargets =>
      const <AccountKind>{AccountKind.liquid};

  @override
  Set<AccountKind> get incomingSources =>
      const <AccountKind>{AccountKind.liquid};

  @override
  void validateTransfer({
    required AccountRecord from,
    required AccountRecord to,
  }) =>
      _validateOrThrow(from: from, to: to);
}

/// 策略注册表（全库唯一真源）。业务层只调 [of]，不另写 `kind` switch。
///
/// 【所属模块】service/core · 账户类别策略（注册表）
/// 【实现功能】把四个 [AccountKind] 映射到唯一一份 [AccountKindPolicy]，供 save / transfer / 详情页 / 弹层共用。
/// 【使用限制】表为编译期常量；新增类别必须同时补策略与表项，缺一项即编译期报错；不得在别处复制映射。
/// 【入参与结果】[of] 收 [AccountKind] 同步返回不可变策略，不抛异常、无需 await。
/// 【异常与调用方处理】[of] 不抛异常；未知类别由 Dart 穷尽 switch 在编译期拦截，调用方无需 try/catch。
final class AccountKindPolicies {
  const AccountKindPolicies._();

  /// 取该类别的策略。**穷尽 switch**：新增 `AccountKind` 未补分支时编译期报错，
  /// 不会等到运行时才出现「策略未登记」。
  static AccountKindPolicy of(AccountKind kind) => switch (kind) {
        AccountKind.liquid => const LiquidAccountPolicy(),
        AccountKind.credit => const CreditAccountPolicy(),
        AccountKind.restricted => const RestrictedAccountPolicy(),
        AccountKind.investment => const InvestmentAccountPolicy(),
      };
}
