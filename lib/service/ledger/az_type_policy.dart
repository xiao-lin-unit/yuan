
/// 资债类型策略：把「这一类在界面上问什么、写哪张表、怎么转成 DDL 值」
/// 收成一份编译期常量；页面只读策略，不再按 DDL 列平铺输入框。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】为 A3~A11 / 贷款 / 分期 各登记一份录入字段清单、金额展示口径与可用动作；外键一律登记为选择器，不登记成手填 id；「可空但>0」列标记 emptyAsNull，汇总列由 subComputed 声明式计算；chargeAccount 声明新增时是否可从绑定账户扣款；buyMode 声明股票两种买入模式的字段显隐与成本价算法；负债侧还款出账走 AzRepaymentService，不在此登记。
/// 【使用限制】纯数据、不读库、不依赖 Flutter 与 screens；字段名必须来自 AzSchema.tableColumns；新增类型必须补一条 const 策略并在 of() 的 switch 里登记，漏补即编译期报错。
/// 【入参与结果】AzTypePolicies.of(code) 收类型编码返回不可变 AzTypePolicy；maybeOf 未登记返回 null；all 按 AzSchema.types 顺序返回全部策略。
/// 【异常与调用方处理】of() 对未登记编码抛 ArgumentError；调用方必须先判 maybeOf / 用已登记编码，不得把 null 当有效策略渲染表单。
library;

/// 一个枚举选项：写库存英文 code，界面显示中文。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】登记 choice 字段的「值 → 界面文案」映射。
/// 【使用限制】不可变；value 必须在目标列允许的取值范围内。
/// 【入参与结果】构造收 value / label；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方需保证 value 合法。
class AzChoiceOption {
  const AzChoiceOption(this.value, this.label);

  final String value;
  final String label;
}

/// 支持「是否扣款」的类型在新建时的两种业务模式。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】区分「历史买入补录」（只登记持仓、不扣款）与「新买入」（同事务写账户出账）；字段显隐与成本价算法都按它分派。
/// 【使用限制】仅在 policy.chargeAccount=true 且新建时有意义；编辑时传 null 表示不过滤。
/// 【入参与结果】无入参；枚举常量供 AzFieldSpec.modes 与写入口使用。
/// 【异常与调用方处理】不抛异常。
enum AzEntryMode { backfill, newBuy }

/// 录入控件种类。与 DDL 列类型无关，只决定「这一项在界面上怎么问」。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】区分文本 / 多行 / 金额 / 整数 / 百分数 / 日期 / 开关 / 枚举 / 账户选择 / 资产选择 / 图标选择。
/// 【使用限制】account / asset 不得降级成 integer 文本输入；icon 不得降级成 text。
/// 【入参与结果】无入参；枚举常量供 AzFieldSpec.kind 使用。
/// 【异常与调用方处理】不抛异常；表单按穷尽 switch 渲染，未知种类由调用方报错而非静默放行。
enum AzFieldKind {
  text,
  multiline,
  money,
  integer,
  percent,
  date,
  toggle,
  choice,
  account,
  asset,
  icon,
}

/// 一条录入项。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】登记列名、界面文案、控件种类、写入主表还是次表、默认值与选择范围。
/// 【使用限制】不可变；column 必须在目标表 DDL 中存在；accountKinds / assetKinds 为空表示不限定；modes 只影响显隐与收集，不影响 DDL 列本身。
/// 【入参与结果】构造收字段元数据；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方需保证 required 与业务校验一致。
class AzFieldSpec {
  const AzFieldSpec({
    required this.column,
    required this.label,
    required this.kind,
    this.onMain = false,
    this.required = false,
    this.defaultValue,
    this.options = const <AzChoiceOption>[],
    this.accountKinds = const <String>{},
    this.assetKinds = const <String>{},
    this.emptyAsNull = false,
    this.virtual = false,
    this.modes,
    this.visibleWhenToggle,
  });

  final String column;
  final String label;
  final AzFieldKind kind;
  final bool onMain;
  final bool required;
  final String? defaultValue;
  final List<AzChoiceOption> options;
  final Set<String> accountKinds;
  final Set<String> assetKinds;

  /// 金额留空时写 NULL 而不是 '0'。仅用于 DDL「可空但必须 > 0」的列；
  /// 这类列写 '0' 会被 CHECK 约束拒绝，是新增报错的隐蔽来源。
  final bool emptyAsNull;

  /// 动作参数，不是数据库列：表单照常收集进次表 Map，由写入口消费后删除，
  /// 绝不出现在 INSERT / UPDATE 里。用于「买入金额」这类只参与公式的输入。
  /// 【所属模块】service/core · 资债类型策略
  /// 【实现功能】标记虚拟列，使写入口能区分「要落库的列」与「只用来算别的列的动作参数」。
  /// 【使用限制】column 不得与任何真实 DDL 列同名；必须由 buyMode 消费并移除。
  /// 【入参与结果】构造默认 false；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool virtual;

  /// 只在列出的模式下出现；null 表示两种模式都显示（也是编辑时的行为）。
  final Set<AzEntryMode>? modes;

  /// 仅当同一表单里该 toggle 列的值为「是」时才出现。
  /// 【所属模块】service/core · 资债类型策略
  /// 【实现功能】声明字段的条件显隐依赖；渲染与值收集两处共用同一份声明，保证隐藏字段不入 draft。
  /// 【使用限制】必须是同一次表 / 主表里 `AzFieldKind.toggle` 的列；纯数据，不写库。
  /// 【入参与结果】构造传列名；消费方只读。
  /// 【异常与调用方处理】不抛异常；指错列名时该字段恒不显示（由表单自检兜底）。
  final String? visibleWhenToggle;

  bool showsIn(AzEntryMode? mode) =>
      mode == null || modes == null || modes!.contains(mode);
}

/// 一条由软件算出的次表列（用户不填，编辑时也不重置）。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】声明「目标列 = multiply 两列相乘 + add 各列之和」，由 AzWriteController 在写库前一次性算出。
/// 【使用限制】纯数据；multiply 必须恰好两列且都在同一次表里；add 列缺失按 0 计。
/// 【入参与结果】构造收 column / multiply / add；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方需保证列名已登记在对应次表。
class AzComputedSpec {
  const AzComputedSpec(
    this.column,
    this.multiply, {
    this.add = const <String>[],
  });

  final String column;
  final List<String> multiply;
  final List<String> add;
}

/// 买入公式种类：股票按「单价 × 股数 + 佣金」，基金按「买入金额 − 手续费」反算份额。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】区分两种新买入公式，补录分支（当前价空则回落成本价）两者共用。
/// 【使用限制】不可变；新增公式必须同步改 AzWriteController._applyBuyMode 的分派。
/// 【入参与结果】无入参；消费方按枚举分派。
/// 【异常与调用方处理】不抛异常。
enum AzBuyKind { stock, fund }

/// 「新买入 / 历史补录」两种模式的计算声明。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】声明股票 / 基金各自取哪一列算成本单价、数量与总成本；公式集中在 AzWriteController._applyBuyMode，页面不重算。
/// 【使用限制】纯数据；列名必须在同一次表；只有 A4 股票 / A5 基金登记。
/// 【入参与结果】构造收列名、公式种类与可选文案；消费方只读。
/// 【异常与调用方处理】不抛异常；调用方需自行校验数值 > 0 与费率 < 1。
class AzBuyModeSpec {
  const AzBuyModeSpec({
    required this.priceColumn,
    required this.costPriceColumn,
    required this.quantityColumn,
    this.feeColumn,
    required this.totalCostColumn,
    this.kind = AzBuyKind.stock,
    this.amountColumn,
    this.rateColumn,
    this.debitAmountLabel,
    this.debitTip,
  });

  /// 新买入时用户填的「买入单价 / 当前净值」；补录时是「当前单价 / 当前净值」（空则回落成本单价 / 成本净值）。
  final String priceColumn;
  final String costPriceColumn;
  final String quantityColumn;

  /// 股票佣金列（元）；基金按费率算手续费，不填。
  final String? feeColumn;
  final String totalCostColumn;
  final AzBuyKind kind;

  /// 基金新买入的「买入金额」虚拟列（不是 DDL 列），写入口消费后删除。
  final String? amountColumn;

  /// 基金费率列（REAL，写 0.05 表示 5%）。
  final String? rateColumn;

  /// 「是否扣款」开关里的金额称呼；股票不传沿用类型的 amountLabel。
  final String? debitAmountLabel;

  /// 「是否扣款」开关的 ⓘ 说明：两种模式各代表什么业务动作。
  final String? debitTip;
}

/// 一个具体类型的界面与写入策略。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】集中定义某类型的录入字段、卡片金额标签、详情展示字段与可用动作。
/// 【使用限制】不可变；actions 只允许登记已有实现入口的动作，未实现的动作不登记，避免摆不能用的按钮。
/// 【入参与结果】构造收 code / label / iconKey / fields / amountLabel / infoColumns / actions；派生 mainFields / subFields。
/// 【异常与调用方处理】不抛异常；调用方按 mainFields / subFields 分别收集写库 Map。
/// 历史记录动作的通用中文叫法；类型另有措辞时用 AzTypePolicy.tradeLabels 覆盖。
/// 【所属模块】service/ledger · 资债类型策略
/// 【实现功能】给 buy / sell / rent 三种动作一个默认显示名，避免页面各写一份文案。
/// 【使用限制】编译期常量；key 必须属于 AzTypePolicy.tradeKinds 的取值集合。
/// 【入参与结果】无入参；只读 Map。
/// 【异常与调用方处理】不抛异常。
const Map<String, String> _kTradeFallbackLabels = <String, String>{
  'buy': '买入',
  'sell': '卖出',
  'rent': '出租',
};

class AzTypePolicy {
  const AzTypePolicy({
    required this.code,
    required this.label,
    required this.iconKey,
    required this.fields,
    required this.amountLabel,
    this.currentValueLabel = '当前值',
    this.infoColumns = const <String>[],
    this.actions = const <String>[],
    this.subDefaults = const <String, Object?>{},
    this.subComputed = const <AzComputedSpec>[],
    this.buyMode,
    this.codeUnique = false,
    this.chargeAccount = false,
    this.debitAccountColumn = 'link_account_id',
    this.debitAmountColumn = 'total_cost',
    this.debitDefaultOn = false,
    this.startDateMirrors = const <String>[],
    this.tradeKinds = const <String>[],
    this.tradeLabels = const <String, String>{},
    this.buyAccumulateAmountColumn = '',
    this.buyAccumulateRatioColumn = '',
    this.sellAtValuationColumn = '',
    this.rentGainColumn = '',
    this.sellDisposesAsset = false,
  });

  final String code;
  final String label;
  final String iconKey;
  final List<AzFieldSpec> fields;
  final String amountLabel;

  /// 详情页 Hero 主内容的标签：写「这一类当前值是什么」，与计算口径一一对应。
  /// 【所属模块】service/core · 资债类型策略
  /// 【实现功能】登记资产侧当前值的中文标签（待还本金 / 当前市值 / 当前估值…），负债侧不用。
  /// 【使用限制】纯展示文案；计算真源在 AzMath.assetCurrentValueOf，改标签不换公式。
  /// 【入参与结果】构造默认「当前值」；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final String currentValueLabel;
  final List<String> infoColumns;
  final List<String> actions;

  /// 新建时由软件写入次表的初始值（汇总列的 0），用户不填、编辑时不重置。
  /// 【注意】CHECK>0 的列绝不能放 '0' 到这里，SQLite 会直接拒绝插入。
  final Map<String, Object?> subDefaults;

  /// 写库前由软件按已填字段算出的次表列（如基金持仓成本）。
  final List<AzComputedSpec> subComputed;

  /// 「新买入 / 历史补录」的成本价计算声明；null 表示不区分模式。
  /// 登记后 subComputed 不再负责 total_cost，两者不会重复写同一列。
  final AzBuyModeSpec? buyMode;

  /// 代码是否参与「同类型同码禁止二次新增」校验（股票 / 基金）。
  /// 【所属模块】service/core · 资债类型策略
  /// 【实现功能】声明该类型的 code 列必填且唯一；表单与写入口按此标记查重，软删不占位、归档提示恢复。
  /// 【使用限制】纯标记；登记的类型次表必须有 code 列，且表单字段 required=true。
  /// 【入参与结果】构造默认 false；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool codeUnique;

  /// 资产起始日期的镜像列：该类型已有的专属日期列（如 A3 的借出日期、
  /// 房产 / 车辆的购入日期）由写入口用主表 start_date 单向同步，表单只问一次。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明哪些次表日期列与资产起始日期同源，避免同一天在表单里问两遍。
  /// 【使用限制】只用于资产侧；列名必须在对应次表 DDL 中存在且可空。
  /// 【入参与结果】构造默认空列表；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final List<String> startDateMirrors;

  /// A7~A11 历史记录允许的动作（buy / sell / rent），由策略声明；
  /// 页面按它生成功能格与筛选标签，服务按它校验，不各写一份类型判断。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】登记该类型有哪些已发生的资金动作；与 actions 里的 'record' 配套使用。
  /// 【使用限制】只用于 A7~A11；值必须来自 AzAssetRecordKind 的 dbValue 集合。
  /// 【入参与结果】构造默认空列表；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final List<String> tradeKinds;

  /// 动作 kind → 该类型下的中文叫法（如 A10 的 buy='收购'、sell='兑现'）。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】让同一套记录组件按类型显示符合现实的措辞，页面不写 if (code == ...)。
  /// 【使用限制】纯展示文案；key 必须是 tradeKinds 中的值；缺省回落通用叫法。
  /// 【入参与结果】构造默认空 Map；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final Map<String, String> tradeLabels;

  /// 【实现功能】取该类型下一个记录动作的中文名。
  /// 【使用限制】纯查询；未登记时回落 AzAssetRecordLabels.fallback。
  /// 【入参与结果】收 kind；返回 String。
  /// 【异常与调用方处理】不抛异常。
  String tradeLabelOf(String kind) =>
      tradeLabels[kind] ?? _kTradeFallbackLabels[kind] ?? kind;

  /// 再次买入时要累加投入的次表金额列；空表示本类型不累加投入。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明 buy 动作把本次买入金额累加到哪一列，服务按同一声明写回，页面不写类型判断。
  /// 【使用限制】只用于资产侧次表列；列名必须在对应次表 DDL 中真实存在且可空。
  /// 【入参与结果】构造默认空串；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final String buyAccumulateAmountColumn;

  /// 再次买入时必须输入并累加占比的次表列；空表示不收占比、也不累加。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明 buy 动作要问「本次买入占比」并把占比相加写回哪一列；弹层按它决定是否多一项输入。
  /// 【使用限制】只用于资产侧 REAL 占比列；值写小数（5% → 0.05）。
  /// 【入参与结果】构造默认空串；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final String buyAccumulateRatioColumn;

  /// 卖出金额按当时估值取的次表列；空表示卖出金额由用户自己填。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明 sell 动作不再收金额，而在事务内读该列作为卖出额，页面只做只读展示。
  /// 【使用限制】只用于资产侧估值列；未录入估值时服务拒绝卖出并提示先录入，不改估值本身。
  /// 【入参与结果】构造默认空串；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final String sellAtValuationColumn;

  /// 出租要累加收益的主表列；空表示出租只记资金动作、不累加收益。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明 rent 动作把本次租金累加到主表哪一列（A7/A8 = total_gain），服务按同一声明写回；资金另由 income 入账到流动账户。
  /// 【使用限制】只用于资产侧主表列；与次表估值列无关，写它不改市值。
  /// 【入参与结果】构造默认空串；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final String rentGainColumn;

  /// 卖出后该资产是否不再存在（整笔处置，软删主表）。
  /// 【所属模块】service/ledger · 资债类型策略
  /// 【实现功能】声明 sell 动作是整笔卖出：一套房 / 一辆车不能卖一半，卖出后资产从活跃列表消失，服务同事务走生命周期软删。
  /// 【使用限制】只用于资产侧；为 true 时服务在写记录与流水之后软删主表；次表与历史记录保留可追溯。
  /// 【入参与结果】构造默认 false；消费方只读。
  /// 【异常与调用方处理】不抛异常。
  final bool sellDisposesAsset;

  /// 新增时是否允许「本次从绑定账户扣款」。只在新建表单出现，编辑不重扣。
  /// 打开后表单会在 [debitAccountColumn] 下方渲染一个开关，写入口按
  /// [debitAmountColumn] 的金额走 AccountLedger.debit 记 asset_buy 流水。
  final bool chargeAccount;

  /// 扣款账户取主表哪一列（外键列，必须是账户选择器而非手填 id）。
  final String debitAccountColumn;

  /// 扣款金额取次表哪一列（通常是 subComputed 算出的汇总列）。
  final String debitAmountColumn;

  /// 新增表单里「是否扣款」开关的默认值。
  /// 草案 3.3 / 3.4：A4 股票、A5 基金的「买入」本来就是资金动作，默认开；
  /// 其余类型按「新增资产只记录不推演」（想法 515）默认关，用户想扣才打开。
  final bool debitDefaultOn;

  List<AzFieldSpec> get mainFields => fields
      .where((AzFieldSpec f) => f.onMain)
      .toList(growable: false);

  List<AzFieldSpec> get subFields => fields
      .where((AzFieldSpec f) => !f.onMain)
      .toList(growable: false);
}

/// 11 份策略的唯一注册表（与账户侧 AccountKindPolicies 同一模式）。
/// 【所属模块】service/core · 资债类型策略
/// 【实现功能】按类型编码取策略；页面、表单、详情、卡片都从这里读，不在各自文件里写 if/else。
/// 【使用限制】全部为编译期常量；of() 用穷尽 switch，新增 AzSchema.types 成员必须同步补 case。
/// 【入参与结果】of(code) 返回 AzTypePolicy；maybeOf(code) 返回可空；all 返回全部策略。
/// 【异常与调用方处理】of() 未登记抛 ArgumentError，调用方需自行 try/catch 或先用 maybeOf 判空。
class AzTypePolicies {
  const AzTypePolicies._();

  static const AzChoiceOption _month = AzChoiceOption('month', '月');
  static const AzChoiceOption _quarter = AzChoiceOption('quarter', '季');
  static const AzChoiceOption _year = AzChoiceOption('year', '年');
  static const AzChoiceOption _week = AzChoiceOption('week', '周');
  static const AzChoiceOption _day = AzChoiceOption('day', '天');

  static const AzTypePolicy _a3 = AzTypePolicy(
    code: 'A3',
    label: '借出',
    iconKey: 'finance',
    amountLabel: '借出金额',
    currentValueLabel: '待还本金',
    infoColumns: <String>[
      'amount',
      'repaid_amount',
      'confirmed_repaid',
      'lent_at',
      'due_at',
      'has_interest',
      'annual_rate',
      'repay_state',
    ],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'amount',
    debitDefaultOn: false,
    actions: <String>['edit', 'repay', 'badDebt', 'archive', 'delete'],
    startDateMirrors: <String>['lent_at'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'finance',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '从哪张卡借出',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'amount',
        label: '借出金额',
        kind: AzFieldKind.money,
        required: true,
      ),
            AzFieldSpec(column: 'due_at', label: '约定归还日', kind: AzFieldKind.date),
      AzFieldSpec(
        column: 'has_interest',
        label: '是否计息',
        kind: AzFieldKind.toggle,
        defaultValue: '0',
      ),
      AzFieldSpec(
        column: 'annual_rate',
        label: '年利率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'voucher_note',
        label: '凭证备注',
        kind: AzFieldKind.text,
      ),
    ],
  );

  static const AzTypePolicy _a4 = AzTypePolicy(
    code: 'A4',
    label: '股票',
    iconKey: 'finance',
    amountLabel: '持仓成本',
    currentValueLabel: '当前市值',
    // 两种模式共用一套写入口，公式由 buyMode 声明：
    //  · 新买入  cost_price = (买入单价 × 本次买入数量 + 佣金) / 数量
    //            total_cost = 买入单价 × 数量 + 佣金
    //  · 补录    current_price 留空时回落 cost_price；
    //            total_cost = cost_price × 数量；不写账户流水。
    // 补录要问已缴税与已确认收入；首次买入还没有这些，不显示。
    buyMode: const AzBuyModeSpec(
      priceColumn: 'current_price',
      costPriceColumn: 'cost_price',
      quantityColumn: 'total_quantity',
      feeColumn: 'total_commission',
      totalCostColumn: 'total_cost',
      debitTip:
          '关＝历史买入补录：只登记已有持仓，不从股票账户扣款，也不写账户流水。'
          '开＝首次买入：按买入单价、数量、手续费算出成本价，并从绑定的投资账户扣款。',
    ),
    codeUnique: true,
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'total_cost',
    debitDefaultOn: true,
    infoColumns: <String>[
      'code', 'cost_price', 'total_quantity', 'current_price', 'total_cost',
    ],
    // 详情页三个动作入口（再次买入 / 卖出 / 登记分红）；实时价用持仓概览区的小按钮改，不占功能格。
    actions: <String>['edit', 'buyAgain', 'sell', 'dividend', 'archive', 'delete'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'finance',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定的投资账户',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'investment'},
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'code',
        label: '证券代码',
        kind: AzFieldKind.text,
        required: true,
      ),
      // ── 历史买入补录（不扣款）：数量、成本、已缴税、已确认收入 ──
      AzFieldSpec(
        column: 'cost_price',
        label: '成本单价',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'total_quantity',
        label: '持股数量',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'current_price',
        label: '当前单价',
        kind: AzFieldKind.money,
        emptyAsNull: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'total_stamp_tax',
        label: '累计印花税',
        kind: AzFieldKind.money,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'total_dividend_tax',
        label: '累计红利税',
        kind: AzFieldKind.money,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'confirmed_income',
        label: '确认收入',
        kind: AzFieldKind.money,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      // ── 新买入（扣款）────────────────────────────────────────
      AzFieldSpec(
        column: 'current_price',
        label: '买入单价',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
      AzFieldSpec(
        column: 'total_quantity',
        label: '本次买入数量',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
      AzFieldSpec(
        column: 'total_commission',
        label: '佣金',
        kind: AzFieldKind.money,
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
    ],
  );


  /// 基金新增两种模式（与股票同源，公式由 buyMode 声明，页面不重算）：
  ///  · 补录：填成本净值 / 份额 / 确认收入；当前净值留空回落成本净值；
  ///          total_cost = 成本净值 × 份额；不写账户流水。
  ///  · 新买入：手续费 = 买入金额 × 费率；份额 =（买入金额 − 手续费）/ 当前净值；
  ///          cost_nav = 买入金额 / 份额（手续费摊入成本净值）；total_cost = 买入金额。
  ///  买入金额是虚拟列，只参与公式、不落库；费率写小数（5% → 0.05）。
  static const AzTypePolicy _a5 = AzTypePolicy(
    code: 'A5',
    label: '基金',
    iconKey: 'finance',
    amountLabel: '持仓成本',
    currentValueLabel: '当前市值',
    // 不再用 subComputed 算 total_cost：两种模式统一由 buyMode 算，
    // 避免「补录用乘法、新买入用金额」两套公式互相覆盖。
    buyMode: const AzBuyModeSpec(
      kind: AzBuyKind.fund,
      priceColumn: 'current_nav',
      costPriceColumn: 'cost_nav',
      quantityColumn: 'quantity',
      totalCostColumn: 'total_cost',
      amountColumn: '_fundBuyAmount',
      rateColumn: 'fee_rate',
      debitAmountLabel: '买入金额',
      debitTip:
          '关＝历史持有补录：填成本净值、份额与确认收入，不从账户扣款，也不写账户流水。'
          '开＝首次买入：按买入金额、当前净值与买入费率算出份额和成本净值，'
          '并从默认扣款账户扣款。',
    ),
    codeUnique: true,
    infoColumns: <String>[
      'code', 'current_nav', 'quantity', 'cost_nav', 'total_cost',
      'confirmed_income', 'fee_rate', 'total_redemption_fee',
      'has_lock_period', 'lock_value', 'lock_unit',
    ],
    // 「是否扣款」是新增动作开关，不是数据库列；选了才同事务写账户 asset_buy。
    chargeAccount: true,
    debitAccountColumn: 'default_account_id',
    debitAmountColumn: 'total_cost',
    debitDefaultOn: true,
    actions: <String>['edit', 'buyAgain', 'sell', 'archive', 'delete'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'finance',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（统计用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'code',
        label: '基金代码',
        kind: AzFieldKind.text,
        required: true,
      ),
      AzFieldSpec(
        column: 'default_account_id',
        label: '默认扣款账户',
        kind: AzFieldKind.account,
        accountKinds: <String>{'liquid'},
      ),
      // ── 历史持有补录（不扣款）：成本净值、份额、当前净值、确认收入 ──
      AzFieldSpec(
        column: 'cost_nav',
        label: '成本净值',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'quantity',
        label: '持有份额',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'current_nav',
        label: '当前净值',
        kind: AzFieldKind.money,
        emptyAsNull: true,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'confirmed_income',
        label: '确认收入',
        kind: AzFieldKind.money,
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      // ── 新买入（扣款）：净值、买入金额、费率；份额由软件算 ──────
      AzFieldSpec(
        column: 'current_nav',
        label: '买入净值',
        kind: AzFieldKind.money,
        required: true,
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
      AzFieldSpec(
        column: '_fundBuyAmount',
        label: '买入金额',
        kind: AzFieldKind.money,
        required: true,
        virtual: true,
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
      AzFieldSpec(
        column: 'fee_rate',
        label: '买入费率（%）',
        kind: AzFieldKind.percent,
        required: true,
        defaultValue: '0',
        modes: <AzEntryMode>{AzEntryMode.newBuy},
      ),
      // 封闭期是产品属性，与买入时点无关，两种模式都可选填。
      AzFieldSpec(
        column: 'has_lock_period',
        label: '是否有封闭期',
        kind: AzFieldKind.toggle,
        defaultValue: '0',
      ),
      AzFieldSpec(
        column: 'lock_value',
        label: '封闭期数值',
        kind: AzFieldKind.money,
        emptyAsNull: true,
      ),
      AzFieldSpec(
        column: 'lock_unit',
        label: '封闭期单位',
        kind: AzFieldKind.choice,
        options: <AzChoiceOption>[_month, _day, _year],
      ),
    ],
  );

  static const AzTypePolicy _a6 = AzTypePolicy(
    code: 'A6',
    label: '其他投资',
    iconKey: 'finance',
    amountLabel: '投入金额',
    currentValueLabel: '当前市值',
    infoColumns: <String>['code', 'invest_amount', 'due_at', 'annual_rate', 'income_amount'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'account_id',
    debitAmountColumn: 'invest_amount',
    debitDefaultOn: false,
    actions: <String>['buyAgain', 'sell', 'archive', 'edit', 'delete'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'finance',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '关联账户',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'account_id',
        label: '默认扣款账户',
        kind: AzFieldKind.account,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(column: 'code', label: '产品代码', kind: AzFieldKind.text),
      AzFieldSpec(
        column: 'invest_amount',
        label: '投入金额',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(column: 'due_at', label: '到期日', kind: AzFieldKind.date),
      AzFieldSpec(
        column: 'cycle_value',
        label: '周期数值',
        kind: AzFieldKind.money,
        emptyAsNull: true,
      ),
      AzFieldSpec(
        column: 'cycle_unit',
        label: '周期单位',
        kind: AzFieldKind.choice,
        options: <AzChoiceOption>[_month, _quarter, _year, _day],
      ),
      AzFieldSpec(
        column: 'annual_rate',
        label: '年化收益率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'income_amount',
        label: '到期收入金额',
        kind: AzFieldKind.money,
        emptyAsNull: true,
      ),
    ],
  );

  static const AzTypePolicy _a7 = AzTypePolicy(
    code: 'A7',
    label: '房产',
    iconKey: 'property',
    amountLabel: '当前估值',
    currentValueLabel: '当前估值',
    infoColumns: <String>['purchase_amount', 'current_value', 'bought_at', 'use_mode', 'monthly_rent'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'purchase_amount',
    debitDefaultOn: false,
    // 房产 / 车辆每买一次就是一个新资产，买入只有一次；卖出即整笔处置、资产不再存在；
    // 出租只累加总收益并把钱转入流动账户，三个动作都不改市值。
    actions: <String>['sell', 'rent', 'edit', 'archive', 'delete'],
    tradeKinds: const <String>['buy', 'sell', 'rent'],
    tradeLabels: const <String, String>{'buy': '买入', 'sell': '卖出', 'rent': '出租'},
    rentGainColumn: 'total_gain',
    sellDisposesAsset: true,
    startDateMirrors: <String>['bought_at'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'property',
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（扣款用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'purchase_amount',
        label: '购入金额',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'renovation_amount',
        label: '装修花费',
        kind: AzFieldKind.money,
      ),
      AzFieldSpec(
        column: 'current_value',
        label: '当前估值',
        kind: AzFieldKind.money,
        required: true,
      ),
            AzFieldSpec(
        column: 'use_mode',
        label: '使用方式',
        kind: AzFieldKind.choice,
        options: <AzChoiceOption>[
          AzChoiceOption('self', '自用'),
          AzChoiceOption('rent', '出租'),
          AzChoiceOption('idle', '空置'),
        ],
        defaultValue: 'self',
      ),
      AzFieldSpec(
        column: 'monthly_rent',
        label: '月租金',
        kind: AzFieldKind.money,
      ),
    ],
  );

  static const AzTypePolicy _a8 = AzTypePolicy(
    code: 'A8',
    label: '车辆',
    iconKey: 'car',
    amountLabel: '当前估值',
    currentValueLabel: '当前估值',
    infoColumns: <String>['purchase_amount', 'current_value', 'bought_at'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'purchase_amount',
    debitDefaultOn: false,
    // 房产 / 车辆每买一次就是一个新资产，买入只有一次；卖出即整笔处置、资产不再存在；
    // 出租只累加总收益并把钱转入流动账户，三个动作都不改市值。
    actions: <String>['sell', 'rent', 'edit', 'archive', 'delete'],
    tradeKinds: const <String>['buy', 'sell', 'rent'],
    tradeLabels: const <String, String>{'buy': '买入', 'sell': '卖出', 'rent': '出租'},
    rentGainColumn: 'total_gain',
    sellDisposesAsset: true,
    startDateMirrors: <String>['bought_at'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'car',
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（扣款用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'purchase_amount',
        label: '购入金额',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'current_value',
        label: '当前估值',
        kind: AzFieldKind.money,
        required: true,
      ),
          ],
  );

  static const AzTypePolicy _a9 = AzTypePolicy(
    code: 'A9',
    label: '贵重物',
    iconKey: 'gift',
    amountLabel: '持仓成本',
    currentValueLabel: '当前价值',
    infoColumns: <String>['total_cost', 'current_quantity', 'current_unit_price'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'total_cost',
    debitDefaultOn: false,
    actions: <String>['buyAgain', 'sell', 'edit', 'archive', 'delete'],
    tradeKinds: const <String>['buy', 'sell'],
    tradeLabels: const <String, String>{'buy': '买入', 'sell': '卖出'},
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'gift',
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（扣款用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'total_cost',
        label: '总成本',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'current_quantity',
        label: '当前数量',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'current_unit_price',
        label: '当前单价',
        kind: AzFieldKind.money,
        required: true,
      ),
    ],
  );

  static const AzTypePolicy _a10 = AzTypePolicy(
    code: 'A10',
    label: '生意和股份',
    iconKey: 'finance',
    amountLabel: '当前估值',
    currentValueLabel: '当前估值',
    infoColumns: <String>['invest_amount', 'share_ratio', 'current_value'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'invest_amount',
    debitDefaultOn: false,
    actions: <String>['buyAgain', 'sell', 'edit', 'archive', 'delete'],
    tradeKinds: const <String>['buy', 'sell'],
    tradeLabels: const <String, String>{'buy': '收购', 'sell': '兑现'},
    buyAccumulateAmountColumn: 'invest_amount',
    buyAccumulateRatioColumn: 'share_ratio',
    sellAtValuationColumn: 'current_value',
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'finance',
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（扣款用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'invest_amount',
        label: '投入金额',
        kind: AzFieldKind.money,
      ),
      AzFieldSpec(
        column: 'share_ratio',
        label: '份额比例（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'current_value',
        label: '当前估值',
        kind: AzFieldKind.money,
        emptyAsNull: true,
      ),
    ],
  );

  static const AzTypePolicy _a11 = AzTypePolicy(
    code: 'A11',
    label: '其他',
    iconKey: 'other',
    amountLabel: '当前估值',
    currentValueLabel: '当前估值',
    infoColumns: <String>['cost', 'current_value'],
    // 「是否扣款」是新增动作开关，不是数据库列；
    // 选了才走账户侧 asset_buy 出账，与资产主次表同事务。
    chargeAccount: true,
    debitAccountColumn: 'link_account_id',
    debitAmountColumn: 'cost',
    debitDefaultOn: false,
    actions: <String>['buyAgain', 'sell', 'edit', 'archive', 'delete'],
    tradeKinds: const <String>['buy', 'sell'],
    tradeLabels: const <String, String>{'buy': '买入', 'sell': '卖出'},
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '起始日期',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'other',
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '绑定账户（扣款用）',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'cost',
        label: '成本',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'current_value',
        label: '当前估值',
        kind: AzFieldKind.money,
        emptyAsNull: true,
      ),
    ],
  );

  static const AzTypePolicy _loan = AzTypePolicy(
    code: '贷款',
    label: '贷款',
    iconKey: 'accounts',
    amountLabel: '剩余待还本金',
    infoColumns: <String>[
      'loan_amount',
      'service_fee',
      'opening_repaid_total',
      'opening_repaid_principal',
      'repay_method',
      'annual_rate',
      'total_terms',
      'term_unit',
      'repay_day',
    ],
    actions: <String>['repay', 'prepay', 'withdraw', 'archive', 'edit', 'delete'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'accounts',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '放款到账账户',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '放款日',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'end_date',
        label: '到期日',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'loan_amount',
        label: '合同本金',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'service_fee',
        label: '服务费',
        kind: AzFieldKind.money,
        defaultValue: '0',
      ),
      // 期初快照只在新增时出现：负债策略没有 buyMode，编辑时 az_entry_sheet
      // 传 AzEntryMode.newBuy，modes={backfill} 的字段随之隐藏，避免改了
      // 期初值却不重算 paid_terms / remaining_principal 的双真源。
      // 顺序按「金额一组、期数一组」：已还总额 / 已还本金紧跟合同本金，
      // 上线前已还期数紧挨总期数，不让用户在一堆数字里来回找。
      AzFieldSpec(
        column: 'opening_repaid_total',
        label: '上线前已还总额',
        kind: AzFieldKind.money,
        defaultValue: '0',
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'opening_repaid_principal',
        label: '上线前已还本金',
        kind: AzFieldKind.money,
        defaultValue: '0',
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'repay_method',
        label: '还款方式',
        kind: AzFieldKind.choice,
        options: <AzChoiceOption>[
          AzChoiceOption('equal_principal', '等额本金'),
          AzChoiceOption('equal_installment', '等额本息'),
          AzChoiceOption('interest_first', '先息后本'),
          AzChoiceOption('lump_sum', '一次性还本付息'),
          AzChoiceOption('revolving', '随借随还'),
        ],
        defaultValue: 'equal_installment',
      ),
      AzFieldSpec(
        column: 'annual_rate',
        label: '年利率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'total_terms',
        label: '总期数',
        kind: AzFieldKind.integer,
      ),
      AzFieldSpec(
        column: 'opening_paid_terms',
        label: '上线前已还期数',
        kind: AzFieldKind.integer,
        defaultValue: '0',
        modes: <AzEntryMode>{AzEntryMode.backfill},
      ),
      AzFieldSpec(
        column: 'term_unit',
        label: '期数单位',
        kind: AzFieldKind.choice,
        options: <AzChoiceOption>[_month, _quarter, _year, _week, _day],
        defaultValue: 'month',
      ),
      AzFieldSpec(
        column: 'repay_day',
        label: '每期还款日',
        kind: AzFieldKind.integer,
      ),
      AzFieldSpec(
        column: 'overdue_penalty_rate',
        label: '逾期罚息率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'prepay_penalty_rate',
        label: '提前还款违约金率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'has_collateral',
        label: '是否有抵押',
        kind: AzFieldKind.toggle,
        defaultValue: '0',
      ),
      // 选「否」时整个字段不渲染、不收集，link_asset_id 落 NULL（不指定）。
      AzFieldSpec(
        column: 'link_asset_id',
        label: '抵押资产',
        kind: AzFieldKind.asset,
        assetKinds: <String>{'A7', 'A8'},
        visibleWhenToggle: 'has_collateral',
      ),
    ],
  );

  static const AzTypePolicy _installment = AzTypePolicy(
    code: '分期',
    label: '分期',
    iconKey: 'accounts',
    amountLabel: '剩余待还本金',
    infoColumns: <String>[
      'installment_amount',
      'total_terms',
      'repay_day',
      'annual_rate',
      'per_term_fee_rate',
    ],
    actions: <String>['repay', 'prepay', 'archive', 'edit', 'delete'],
    fields: <AzFieldSpec>[
      AzFieldSpec(
        column: 'name',
        label: '名称',
        kind: AzFieldKind.text,
        onMain: true,
        required: true,
      ),
      AzFieldSpec(
        column: 'icon_key',
        label: '图标',
        kind: AzFieldKind.icon,
        onMain: true,
        required: true,
        defaultValue: 'accounts',
      ),
      AzFieldSpec(
        column: 'link_account_id',
        label: '每期扣款账户',
        kind: AzFieldKind.account,
        onMain: true,
        accountKinds: <String>{'liquid'},
      ),
      AzFieldSpec(
        column: 'start_date',
        label: '分期起始日',
        kind: AzFieldKind.date,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'note',
        label: '备注',
        kind: AzFieldKind.multiline,
        onMain: true,
      ),
      AzFieldSpec(
        column: 'installment_amount',
        label: '分期总额',
        kind: AzFieldKind.money,
        required: true,
      ),
      AzFieldSpec(
        column: 'total_terms',
        label: '总期数',
        kind: AzFieldKind.integer,
        required: true,
        defaultValue: '12',
      ),
      AzFieldSpec(
        column: 'repay_day',
        label: '每期还款日',
        kind: AzFieldKind.integer,
      ),
      AzFieldSpec(
        column: 'annual_rate',
        label: '年利率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'per_term_fee_rate',
        label: '每期手续费率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'overdue_penalty_rate',
        label: '逾期罚息率（%）',
        kind: AzFieldKind.percent,
      ),
      AzFieldSpec(
        column: 'mount_creditcard_id',
        label: '挂载信用卡',
        kind: AzFieldKind.account,
        accountKinds: <String>{'credit'},
      ),
    ],
  );

  static const Map<String, AzTypePolicy> _byCode = <String, AzTypePolicy>{
    'A3': _a3,
    'A4': _a4,
    'A5': _a5,
    'A6': _a6,
    'A7': _a7,
    'A8': _a8,
    'A9': _a9,
    'A10': _a10,
    'A11': _a11,
    '贷款': _loan,
    '分期': _installment,
  };

  static AzTypePolicy? maybeOf(String code) => _byCode[code];

  static AzTypePolicy of(String code) {
    final AzTypePolicy? policy = _byCode[code];
    if (policy == null) {
      throw ArgumentError('未登记的资债类型：$code');
    }
    return policy;
  }

  static List<AzTypePolicy> get all => _byCode.values.toList(growable: false);
}
