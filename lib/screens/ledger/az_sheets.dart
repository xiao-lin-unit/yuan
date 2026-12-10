import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../database/account/account_record.dart';
import '../../database/ledger/az_record.dart';
import '../../database/ledger/az_schema.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/category_sheet_content.dart';
import 'package:yuan/components/sheet/contents/confirm_sheet_content.dart';
import 'package:yuan/components/sheet/contents/form_sheet_content.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/service/account/account_controller.dart';
import '../../service/core/az_type_policy.dart';
import '../../service/ledger/az_asset_loan_service.dart';
import '../../service/ledger/az_controller.dart';
import '../../utils/money_format.dart';
import 'widgets/az_cards.dart';
import 'widgets/az_editor_fields.dart';

// ── 页面私有文案（样式一律走全局层）─────────────────────────────
const String _kDeleteDesc = '删除后进入回收站，主表与次表记录都会保留，只是不再显示。';

/// 「本次是否从绑定账户扣款」是**动作开关**，不是数据库列，所以单独一个 key，
/// 不进 AzFieldSpec、也不出现在 _collectPolicy 的写库 Map 里。
const String _kDebitKey = '_debitFromAccount';

/// 再次买入弹层用短文案：这一动作本身不是「新增一只股票」。
const String _kStockBuyAgainTip =
    '关＝只补登一条历史买入批次，不从账户扣款；'
    '开＝本次买入从扣款账户出账，成本价按加权平均重算。';

/// 一次新增 / 编辑提交上来的字段值。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】承载动态表单填出的主表字段与次表字段，交给 AzWriteController 写库。
/// 【使用限制】不可变；键必须来自 AzTypePolicy.fields；金额一律 String；百分数写小数；日期列已转成毫秒整数。
/// 【入参与结果】构造收 mainValues / subValues；消费方只读字段。
/// 【异常与调用方处理】不抛异常；空 Map 表示没有可编辑字段，调用方按「只建主表」处理。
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
/// 【实现功能】承载实还金额与「是否提前还款 / 是否还本期 / 是否有违约金 / 结清规则」等动作开关。
/// 【使用限制】不可变；金额单位元；settleRule 用草案的英文 code；软件不判断用户是否一次性还清。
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
Future<AzTypeSpec?> showAzTypeSheet(BuildContext context, {required String side}) {
  final List<SheetCategory<AzTypeSpec>> categories = <SheetCategory<AzTypeSpec>>[];
  for (final AzTypeGroup g in AzSchema.groups) {
    if (g.side != side) continue;
    for (final AzTypeSpec t in AzSchema.typesOfGroup(g.key)) {
      categories.add(SheetCategory<AzTypeSpec>(
        value: t,
        label: '${g.label} · ${t.label}',
        icon: azTypeIcon(t),
      ));
    }
  }
  return AppSheetShell.show<AzTypeSpec>(
    context,
    header: SheetHeader(
      title: side == 'asset' ? '新增资产' : '新增负债',
      subtitle: '请选择类型',
      centered: true,
      leading: const SheetCloseButton(),
    ),
    child: CategorySheetContent<AzTypeSpec>(
      categories: categories,
      allLabel: '全部类型',
    ),
  );
}

/// ① 新增 / 编辑：表单项由「类型策略」给出，不再按 DDL 列平铺。
/// 关联账户 / 抵押资产 / 图标 / 日期 / 枚举都有对应控件，用户不填技术主键。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】按 AzTypePolicy 渲染一类专属字段，提交后把 SheetFormValues 转成 AzEntryDraft；编辑时带出已有值。
/// 【使用限制】字段名必须来自策略；金额按 String 提交；百分数按界面数值 /100 写库；日期写毫秒；表单不写库。
/// 【入参与结果】收 context / spec / 可选 initialData 与 editId；返回 Future<AzEntryDraft?>，取消返回 null。
/// 【异常与调用方处理】未登记类型由 AzTypePolicies.of 抛 ArgumentError；调用方必须判 null 与 mounted。
Future<AzEntryDraft?> showAzEntrySheet(
  BuildContext context,
  AzTypeSpec spec, {
  AzData? initialData,
  int? editId,
}) async {
  final AzTypePolicy policy = AzTypePolicies.of(spec.code);
  // 扣款只发生在「新建」这一次动作；编辑已有持仓不再重复扣钱。
  final bool allowDebit = policy.chargeAccount && editId == null;
  final String debitLabel =
      '本次从绑定账户扣款（按${_debitAmountLabel(policy)}）';
  final AzRecord? main = (initialData == null || editId == null)
      ? null
      : _findMain(initialData, spec.side, editId);
  final AzRecord? sub = (initialData == null || editId == null)
      ? null
      : initialData.subFor(editId, spec.subTable);

  // 选择器的数据来自真实账本：账户显示名称、资产显示名称，值只写 id。
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) => a.deletedAt == null && !a.archived)
      .toList(growable: false);
  final List<AzRecord> assets =
      context.read<AzController>().data.assets.toList(growable: false);

  final AzData data = context.read<AzController>().data;
  final FormSheetController controller = FormSheetController();
  // 跨字段校验：代码唯一（股票 / 基金）、扣款必选账户、买入类数值合法。
  // onSubmit 抛错时 FormSheetContent 保留弹窗并提示，用户不用重填一遍。
  final Future<void> Function(SheetFormValues)? onSubmit = allowDebit
      ? (SheetFormValues v) async {
          if (policy.codeUnique) {
            final String code = v.text('code').trim();
            if (code.isEmpty) throw ArgumentError('请填写代码');
            _assertCodeUniqueInMemory(data, spec, code);
          }
          final AzBuyModeSpec? buy = policy.buyMode;
          if (!v.flag(_kDebitKey)) {
            // 历史持有补录：成本单价 / 成本净值与数量必填，累计税费、收入非负。
            if (buy != null) {
              final double? cost =
                  double.tryParse(v.text(buy.costPriceColumn).trim());
              final double? qty =
                  double.tryParse(v.text(buy.quantityColumn).trim());
              if ((cost ?? 0) <= 0 || (qty ?? 0) <= 0) {
                throw ArgumentError(buy.kind == AzBuyKind.fund
                    ? '请填写大于 0 的成本净值与持有份额'
                    : '请填写大于 0 的成本单价与持股数量');
              }
              for (final String col in <String>[
                'total_stamp_tax',
                'total_dividend_tax',
                'confirmed_income',
              ]) {
                if (v.contains(col)) {
                  final double? d = double.tryParse(v.text(col).trim());
                  if (d != null && d < 0) {
                    throw ArgumentError('累计税费与确认收入不能为负');
                  }
                }
              }
            }
            return;
          }
          final Object? raw = v.raw(policy.debitAccountColumn);
          if (raw is! int || raw <= 0) {
            throw ArgumentError('选择扣款时请先绑定扣款账户');
          }
          if (buy != null) {
            if (buy.kind == AzBuyKind.fund) {
              // 基金新买入：份额由软件算，表单只校验三个输入。
              final double? nav =
                  double.tryParse(v.text(buy.priceColumn).trim());
              final double? amount =
                  double.tryParse(v.text(buy.amountColumn!).trim());
              final double? ratePct =
                  double.tryParse(v.text(buy.rateColumn!).trim());
              if ((nav ?? 0) <= 0 || (amount ?? 0) <= 0) {
                throw ArgumentError('请填写大于 0 的买入净值与买入金额');
              }
              if (ratePct == null || ratePct < 0 || ratePct >= 100) {
                throw ArgumentError('买入费率须在 0 到 100% 之间');
              }
              return;
            }
            // 股票新买入：单价与数量必填，佣金非负。
            final double? price =
                double.tryParse(v.text(buy.priceColumn).trim());
            final double? qty =
                double.tryParse(v.text(buy.quantityColumn).trim());
            if ((price ?? 0) <= 0 || (qty ?? 0) <= 0) {
              throw ArgumentError('请填写大于 0 的买入单价与买入数量');
            }
            final double? fee =
                double.tryParse(v.text(buy.feeColumn!).trim());
            if (fee != null && fee < 0) {
              throw ArgumentError('佣金不能为负');
            }
            return;
          }
          // 其余支持扣款的类型：直接看录入金额，避免到 SQL 层才炸。
          final double? d =
              double.tryParse(v.text(policy.debitAmountColumn).trim());
          if (d == null || d <= 0) {
            throw ArgumentError(
                '选择扣款时请先填写大于 0 的${_debitAmountLabel(policy)}');
          }
        }
      : null;
  final SheetFormValues? values = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editId == null ? '新增${spec.label}' : '编辑${spec.label}',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: _AzEntryFormBody(
      policy: policy,
      main: main,
      sub: sub,
      accounts: accounts,
      assets: assets,
      allowDebit: allowDebit,
      debitLabel: debitLabel,
      controller: controller,
      onSubmit: onSubmit,
    ),
  );
  if (values == null) return null;
  final bool debit = allowDebit && values.flag(_kDebitKey);
  // 编辑时按补录口径（只显示成本单价、当前单价、持股数量），避免两套同列
  // 字段同时出现；新建按开关最终值分派模式。
  final AzEntryMode? mode = allowDebit
      ? (debit ? AzEntryMode.newBuy : AzEntryMode.backfill)
      : (policy.buyMode != null ? AzEntryMode.backfill : null);
  final AzEntryDraft draft = _collectPolicy(
    policy,
    values,
    debitFromAccount: debit,
    mode: mode,
  );
  // 汇总列的初始值只在新建时补：编辑时重写的 0 会抹掉已有持仓成本。
  if (editId != null || policy.subDefaults.isEmpty) return draft;
  return AzEntryDraft(
    mainValues: draft.mainValues,
    subValues: <String, Object?>{...draft.subValues, ...policy.subDefaults},
    debitFromAccount: draft.debitFromAccount,
  );
}

/// 按「是否扣款」开关切换字段集的表单体。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】持有开关状态，切换时重建 FormSheetContent 的 items；公共字段的已输入值由组件侧保留。
/// 【使用限制】只负责编排，不收集值、不写库；编辑时无开关，按补录口径过滤。
/// 【入参与结果】构造收策略、初值、选择器数据、控制器与 onSubmit；build 返回 FormSheetContent。
/// 【异常与调用方处理】不抛异常；校验与写库异常由 FormSheetContent / 调用方处理。
class _AzEntryFormBody extends StatefulWidget {
  const _AzEntryFormBody({
    required this.policy,
    required this.main,
    required this.sub,
    required this.accounts,
    required this.assets,
    required this.allowDebit,
    required this.debitLabel,
    required this.controller,
    required this.onSubmit,
  });

  final AzTypePolicy policy;
  final AzRecord? main;
  final AzRecord? sub;
  final List<AccountRecord> accounts;
  final List<AzRecord> assets;
  final bool allowDebit;
  final String debitLabel;
  final FormSheetController controller;
  final Future<void> Function(SheetFormValues)? onSubmit;

  @override
  State<_AzEntryFormBody> createState() => _AzEntryFormBodyState();
}

class _AzEntryFormBodyState extends State<_AzEntryFormBody> {
  late bool _debitModeOn;

  @override
  void initState() {
    super.initState();
    _debitModeOn = widget.policy.debitDefaultOn;
  }

  @override
  Widget build(BuildContext context) {
    final AzEntryMode? mode = widget.allowDebit
        ? (_debitModeOn ? AzEntryMode.newBuy : AzEntryMode.backfill)
        : (widget.policy.buyMode != null ? AzEntryMode.backfill : null);
    return FormSheetContent(
      controller: widget.controller,
      items: _policyItems(
        widget.policy,
        widget.main,
        widget.sub,
        widget.accounts,
        widget.assets,
        allowDebit: widget.allowDebit,
        debitLabel: widget.debitLabel,
        mode: mode,
        debitModeOn: _debitModeOn,
        onDebitChanged: (bool v) => setState(() => _debitModeOn = v),
      ),
      onSubmit: widget.onSubmit,
    );
  }
}

/// 股票交易动作的表单结果：单价 / 数量 / 手续费 / 是否扣款 / 到账账户。
/// 【所属模块】screens/ledger · 股票交易弹层
/// 【实现功能】把 FormSheetValues 转成业务层可直接消费的类型化结果，业务层不碰表单 key。
/// 【使用限制】price / quantity 必须 > 0，fee 必须 >= 0；accountId 只在需要账户动作时有值。
/// 【入参与结果】构造收 5 个值；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由表单 onSubmit 与 AzStockTradeService 双重校验。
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
Future<AzStockActionDraft?> _showAzStockActionSheet(
  BuildContext context, {
  required String title,
  required List<SheetFormItem> items,
  bool withDebit = false,
}) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: title,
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
      items: items,
      onSubmit: (SheetFormValues values) async {
        final double? price =
            double.tryParse(values.text(_kStockPriceKey).trim());
        final double? qty =
            double.tryParse(values.text(_kStockQtyKey).trim());
        if ((price ?? 0) <= 0 || (qty ?? 0) <= 0) {
          throw ArgumentError('请填写大于 0 的单价与数量');
        }
        final double? fee = double.tryParse(values.text(_kStockFeeKey).trim());
        if (fee != null && fee < 0) {
          throw ArgumentError('手续费不能为负');
        }
        if (withDebit &&
            values.flag(_kStockDebitKey) &&
            values.raw(_kStockAccountKey) is! int) {
          throw ArgumentError('扣款时请先选择投资账户');
        }
      },
    ),
  );
  if (v == null) return null;
  return AzStockActionDraft(
    price: double.parse(v.text(_kStockPriceKey).trim()),
    quantity: double.parse(v.text(_kStockQtyKey).trim()),
    fee: double.tryParse(v.text(_kStockFeeKey).trim()) ?? 0,
    debit: withDebit ? v.flag(_kStockDebitKey) : true,
    accountId: v.raw(_kStockAccountKey) is int
        ? v.raw(_kStockAccountKey) as int
        : null,
  );
}

/// 再次买入：买入单价、本次买入数量、手续费、是否从绑定账户扣款。
/// 【所属模块】screens/ledger · 股票交易弹层
/// 【实现功能】收集一次新买入的参数；默认扣款，可关闭成历史批次补录。
/// 【使用限制】账户候选只给 K4 投资账户；不写库。
/// 【入参与结果】收 context / 默认账户 id；返回 Future<AzStockActionDraft?>，取消返回 null。
/// 【异常与调用方处理】写库异常由 AzStockTradeService 上抛，本弹层只做字段校验。
Future<AzStockActionDraft?> showAzStockBuySheet(
  BuildContext context, {
  int defaultAccountId = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'investment')
      .toList(growable: false);
  return _showAzStockActionSheet(
    context,
    title: '再次买入',
    withDebit: true,
    items: <SheetFormItem>[
      const SheetFormSingleLineTextItem(
        key: _kStockPriceKey,
        label: '买入单价',
        isRequired: true,
        keyboardType: TextInputType.numberWithOptions(decimal: true),
        validator: _positive,
      ),
      const SheetFormSingleLineTextItem(
        key: _kStockQtyKey,
        label: '本次买入数量',
        isRequired: true,
        keyboardType: TextInputType.numberWithOptions(decimal: true),
        validator: _positive,
      ),
      const SheetFormSingleLineTextItem(
        key: _kStockFeeKey,
        label: '手续费（佣金）',
        keyboardType: TextInputType.numberWithOptions(decimal: true),
      ),
      SheetFormCustomItem(
        key: _kStockAccountKey,
        label: '扣款账户',
        initialValue: defaultAccountId > 0 ? defaultAccountId : null,
        builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
            AzAccountField(
          accounts: accounts,
          initial: defaultAccountId > 0 ? defaultAccountId : null,
          onChanged: onChanged,
          allowEmpty: true,
        ),
      ),
      const SheetFormToggleItem(
        key: _kStockDebitKey,
        label: '从扣款账户扣款',
        initialValue: true,
        infoMessage: _kStockBuyAgainTip,
      ),
    ],
  );
}

/// 卖出：卖出单价、卖出数量、手续费、到账账户；卖出资金自动划入该账户。
Future<AzStockActionDraft?> showAzStockSellSheet(
  BuildContext context, {
  int defaultAccountId = 0,
  double maxQuantity = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'investment')
      .toList(growable: false);
  return _showAzStockActionSheet(
    context,
    title: '卖出',
    items: <SheetFormItem>[
      const SheetFormSingleLineTextItem(
        key: _kStockPriceKey,
        label: '卖出单价',
        isRequired: true,
        keyboardType: TextInputType.numberWithOptions(decimal: true),
        validator: _positive,
      ),
      SheetFormSingleLineTextItem(
        key: _kStockQtyKey,
        label: maxQuantity > 0
            ? '卖出数量（最多 ${_qtyText(maxQuantity)}）'
            : '卖出数量',
        isRequired: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (String s) => _maxQty(s, maxQuantity),
      ),
      const SheetFormSingleLineTextItem(
        key: _kStockFeeKey,
        label: '手续费',
        keyboardType: TextInputType.numberWithOptions(decimal: true),
      ),
      SheetFormCustomItem(
        key: _kStockAccountKey,
        label: '到账账户',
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
  );
}

/// 一次 A3「借出的钱」收回的用户输入。
/// 【所属模块】screens/ledger · A3 收回弹层
/// 【实现功能】承载本次收回金额、方式、日期与备注，交给 AzAssetLoanService 拆分本金 / 利息。
/// 【使用限制】不可变；金额单位元；方式只取 AzLoanRepayMethod 两值；不写库。
/// 【入参与结果】构造收 amount / method / repaidAt / note；消费方只读。
/// 【异常与调用方处理】不抛异常；非法金额由弹层 onSubmit 与服务双重校验。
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
Future<AzLoanRepayDraft?> showAzLoanRepaySheet(
  BuildContext context, {
  required double remainingPrincipal,
  required double pendingInterest,
}) async {
  final DateTime now = DateTime.now();
  final int todayMs = DateTime(now.year, now.month, now.day)
      .millisecondsSinceEpoch;
  final List<AzChoiceOption> methods = <AzChoiceOption>[
    const AzChoiceOption('principal', '还本金（只冲本金）'),
    const AzChoiceOption('principalInterest', '还本息（先结利息）'),
  ];
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '登记收回',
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
        SheetFormCustomItem(
          key: 'method',
          label: '收回方式',
          initialValue: 'principal',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzChoiceField(
            options: methods,
            initial: 'principal',
            onChanged: onChanged,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '本次收回金额（待还本金 '
              '${MoneyFormat.yuan0(remainingPrincipal)}'
              ' · 待收利息 ${MoneyFormat.yuan0(pendingInterest)}）',
          isRequired: true,
          hint: '0.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormCustomItem(
          key: 'repaidAt',
          label: '收回日期',
          initialValue: todayMs,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzDateField(initial: todayMs, onChanged: onChanged),
        ),
        const SheetFormMultiLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        final double? a = double.tryParse(values.text('amount').trim());
        if (a == null || a <= 0) {
          throw ArgumentError('请填写大于 0 的收回金额');
        }
      },
    ),
  );
  if (v == null) return null;
  final double amount = double.tryParse(v.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAt = v.raw('repaidAt');
  final int atMs = rawAt is int ? rawAt : todayMs;
  return AzLoanRepayDraft(
    amount: amount,
    method: v.text('method') == 'principalInterest'
        ? AzLoanRepayMethod.principalInterest
        : AzLoanRepayMethod.principal,
    repaidAt: DateTime.fromMillisecondsSinceEpoch(atMs),
    note: v.text('note').trim(),
  );
}

/// 坏账标记由用户主动切换；软件只切收益公式，不擅自把这笔移出总账。
/// 【所属模块】screens/ledger · A3 收回弹层
/// 【实现功能】二次确认「标记可能收不回 / 取消坏账标记」，确认后调服务。
/// 【使用限制】不写库；取消返回即什么都不做。
/// 【入参与结果】收 context / 名称 / 当前是否坏账 / 确认回调；返回 Future<void>。
/// 【异常与调用方处理】服务异常上抛，由调用方 try/catch 提示。
Future<void> showAzLoanBadDebtSheet(
  BuildContext context, {
  required String name,
  required bool bad,
  required Future<void> Function() onConfirm,
}) async {
  await AppSheetShell.show<void>(
    context,
    header: const SheetHeader(
      title: '坏账标记',
      centered: true,
      leading: SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title: bad ? '取消「$name」的坏账标记？' : '把「$name」标为可能收不回？',
      description: bad
          ? '总收益恢复为累计已收利息。'
          : '总收益改按「确认收回 − 借出金额」计算，可为负。',
      secondaryLabel: '取消',
      primaryLabel: '确认',
      icon: AppIcons.warning,
      onPrimaryAsync: () async {
        await onConfirm();
      },
    ),
  );
}

/// 一次基金「再次买入」的用户输入；份额与成本净值由服务算，不在这里问。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】承载买入净值、买入金额、费率与是否扣款，交给 AzFundTradeService 算份额。
/// 【使用限制】不可变；feeRate 已是小数（5% → 0.05）；不写库。
/// 【入参与结果】构造收 nav / amount / feeRate / debit / accountId；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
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
Future<AzFundBuyDraft?> showAzFundBuySheet(
  BuildContext context, {
  int defaultAccountId = 0,
}) async {
  final List<AccountRecord> accounts = context
      .read<AccountController>()
      .all
      .where((AccountRecord a) =>
          a.deletedAt == null &&
          !a.archived &&
          a.kind.dbValue == 'liquid')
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
          key: _kFundNavKey,
          label: '买入净值',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        const SheetFormSingleLineTextItem(
          key: _kFundAmountKey,
          label: '买入金额',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormSingleLineTextItem(
          key: _kFundRateKey,
          label: '买入费率（%）',
          isRequired: true,
          initialValue: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final double? d = double.tryParse(s.trim());
            if (d == null || d < 0) return '请填不小于 0 的数字';
            if (d >= 100) return '买入费率须小于 100%';
            return null;
          },
        ),
        SheetFormCustomItem(
          key: _kFundAccountKey,
          label: '扣款账户',
          initialValue: defaultAccountId > 0 ? defaultAccountId : null,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              AzAccountField(
            accounts: accounts,
            initial: defaultAccountId > 0 ? defaultAccountId : null,
            onChanged: onChanged,
            allowEmpty: true,
          ),
        ),
        const SheetFormToggleItem(
          key: _kFundDebitKey,
          label: '从扣款账户扣款',
          initialValue: true,
          infoMessage:
              '关＝只补登一条历史买入批次，不从账户扣款；'
              '开＝按买入金额从扣款账户出账，成本净值按加权平均重算。',
        ),
      ],
      onSubmit: (SheetFormValues values) async {
        if (values.flag(_kFundDebitKey) &&
            values.raw(_kFundAccountKey) is! int) {
          throw ArgumentError('扣款时请先选择账户');
        }
      },
    ),
  );
  if (v == null) return null;
  final double nav = double.tryParse(v.text(_kFundNavKey).trim()) ?? 0;
  final double amount = double.tryParse(v.text(_kFundAmountKey).trim()) ?? 0;
  final double pct = double.tryParse(v.text(_kFundRateKey).trim()) ?? 0;
  if (nav <= 0 || amount <= 0) return null;
  return AzFundBuyDraft(
    nav: nav,
    amount: amount,
    feeRate: pct / 100.0,
    debit: v.flag(_kFundDebitKey),
    accountId: v.raw(_kFundAccountKey) is int
        ? v.raw(_kFundAccountKey) as int
        : null,
  );
}

/// 一次基金「卖出」的用户输入；净额与 FIFO 分摊由服务算，不在这里问。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】承载卖出净值、卖出份额、赎回费与到账账户，交给 AzFundTradeService.sell。
/// 【使用限制】不可变；quantity 不得超过已解锁可卖份额；不写库。
/// 【入参与结果】构造收 nav / quantity / fee / accountId；消费方只读。
/// 【异常与调用方处理】不抛异常；合法性由弹层 onSubmit 与服务双重校验。
class AzFundSellDraft {
  const AzFundSellDraft({
    required this.nav,
    required this.quantity,
    required this.fee,
    required this.accountId,
  });

  final double nav;
  final double quantity;
  final double fee;
  final int accountId;
}

const String _kFundSellNavKey = 'sellNav';
const String _kFundSellQtyKey = 'sellQuantity';
const String _kFundSellFeeKey = 'redemptionFee';
const String _kFundSellAccountKey = 'creditAccountId';

/// 基金卖出：净值、份额、赎回费、到账账户；封闭期未解锁的份额提前提示。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】收集一次赎回参数，弹层里就给出「本次最多可卖 X 份」与最近解锁日；提交时二次校验，表单保留已填内容。
/// 【使用限制】账户候选只给流动资金账户；sellable / lockHint 由详情页从共享账本算出；不写库。
/// 【入参与结果】收 context / 默认账户 / 可卖份额 / 封闭期提示；取消返回 null。
/// 【异常与调用方处理】超出可卖份额、账户未选、净额 <= 0 均抛 ArgumentError 保留弹窗；写库异常由服务上抛。
Future<AzFundSellDraft?> showAzFundSellSheet(
  BuildContext context, {
  int defaultAccountId = 0,
  double sellable = 0,
  String lockHint = '',
}) async {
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
        const SheetFormSingleLineTextItem(
          key: _kFundSellNavKey,
          label: '卖出净值',
          isRequired: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
        SheetFormSingleLineTextItem(
          key: _kFundSellQtyKey,
          label: sellable > 0
              ? '卖出份额（最多 ${_qtyText2(sellable)} 份）'
              : '卖出份额',
          isRequired: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final String? base = _positive(s);
            if (base != null) return base;
            if (sellable > 0 && double.parse(s.trim()) > sellable) {
              return '不能超过可卖份额';
            }
            return null;
          },
        ),
        if (lockHint.isNotEmpty)
          SheetFormNoteItem(
            key: '_fundLockHint',
            text: lockHint,
            align: TextAlign.start,
          ),
        SheetFormSingleLineTextItem(
          key: _kFundSellFeeKey,
          label: '赎回费',
          initialValue: '0',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String s) {
            final double? d = double.tryParse(s.trim());
            if (s.trim().isNotEmpty && (d == null || d < 0)) {
              return '请填不小于 0 的数字';
            }
            return null;
          },
        ),
        SheetFormCustomItem(
          key: _kFundSellAccountKey,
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
      ],
      onSubmit: (SheetFormValues values) async {
        if (sellable <= 0) {
          throw ArgumentError('当前没有可卖份额，封闭期内的份额不能卖');
        }
        final Object? raw = values.raw(_kFundSellAccountKey);
        if (raw is! int || raw <= 0) {
          throw ArgumentError('请选择到账账户');
        }
        final double nav =
            double.tryParse(values.text(_kFundSellNavKey).trim()) ?? 0;
        final double qty =
            double.tryParse(values.text(_kFundSellQtyKey).trim()) ?? 0;
        final double fee =
            double.tryParse(values.text(_kFundSellFeeKey).trim()) ?? 0;
        if (nav <= 0 || qty <= 0) {
          throw ArgumentError('请填写大于 0 的卖出净值与份额');
        }
        if (qty > sellable) {
          throw ArgumentError('不能超过可卖份额');
        }
        if (nav * qty - fee <= 0) {
          throw ArgumentError('赎回费不能大于等于赎回金额');
        }
      },
    ),
  );
  if (v == null) return null;
  final Object? raw = v.raw(_kFundSellAccountKey);
  if (raw is! int || raw <= 0) return null;
  return AzFundSellDraft(
    nav: double.tryParse(v.text(_kFundSellNavKey).trim()) ?? 0,
    quantity: double.tryParse(v.text(_kFundSellQtyKey).trim()) ?? 0,
    fee: double.tryParse(v.text(_kFundSellFeeKey).trim()) ?? 0,
    accountId: raw,
  );
}

/// 当前净值由用户自己填，不联网查询；基金列是 NOT NULL，必须大于 0。
/// 【所属模块】screens/ledger · 基金交易弹层
/// 【实现功能】带出旧净值，收一个新净值交给 AzFundTradeService.updateCurrentNav。
/// 【使用限制】不允许清空；不写库。
/// 【入参与结果】收 context / 当前净值；取消返回 null，确认返回 double。
/// 【异常与调用方处理】非法数值由 validator 与 onSubmit 拦截；写库异常由服务上抛。
Future<double?> showAzFundNavSheet(
  BuildContext context, {
  required double currentNav,
}) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '更新当前净值',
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
        SheetFormSingleLineTextItem(
          key: _kFundNavKey,
          label: '当前净值',
          isRequired: true,
          initialValue: currentNav > 0
              ? currentNav.toStringAsFixed(4).replaceAll(RegExp(r'0+$'), '')
                  .replaceAll(RegExp(r'\.$'), '')
              : '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _positive,
        ),
      ],
      onSubmit: null,
    ),
  );
  if (v == null) return null;
  final double nav = double.tryParse(v.text(_kFundNavKey).trim()) ?? 0;
  return nav > 0 ? nav : null;
}

String _qtyText2(double v) =>
    v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

/// 实时价：用户自己填，不联网查询；清空表示暂不估值。
Future<AzStockActionDraft?> showAzStockPriceSheet(BuildContext context) async {
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? v = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '更新实时价',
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
      items: const <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: _kStockPriceKey,
          label: '实时价',
          keyboardType: TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      onSubmit: null,
    ),
  );
  if (v == null) return null;
  final double? p = double.tryParse(v.text(_kStockPriceKey).trim());
  return AzStockActionDraft(
    price: p ?? 0,
    quantity: 1,
    fee: 0,
  );
}

String _qtyText(double v) => v.toStringAsFixed(0);

String? _positive(String v) {
  final double? d = double.tryParse(v.trim());
  if (d == null || d <= 0) return '请填写大于 0 的数字';
  return null;
}

String? _maxQty(String v, double max) {
  final String? base = _positive(v);
  if (base != null) return base;
  if (max > 0 && double.parse(v.trim()) > max) {
    return '不能超过剩余持股数';
  }
  return null;
}


/// 还款动作弹层：常规还本期 / 主动提前还款 / 分期提前结清共用一张表。
/// 【所属模块】screens/ledger · 还款弹层
/// 【实现功能】带出当期应还额作默认金额，收集实还金额与全部动作开关，取消返回 null。
/// 【使用限制】只收集动作输入，不做金额拆分、不判断该不该收违约金；结清规则五值由业务层校验。
/// 【入参与结果】收 context / 名称 / 是否分期 / 建议金额 / 主表已绑定账户 id；返回 Future<AzRepaySheetResult?>，调用方必须判 null 与 mounted。
/// 【异常与调用方处理】不抛异常；无可用账户时 repayAccountId 为 null，调用方须提示先建账户；写库异常由 AzRepaymentService 上抛。
Future<AzRepaySheetResult?> showAzRepaySheet(
  BuildContext context, {
  required String name,
  required bool isInstallment,
  required double suggestedAmount,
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
  final List<AzChoiceOption> settleOptions = <AzChoiceOption>[
    for (final String c in _kSettleRules)
      AzChoiceOption(c, _kEnumLabels[c] ?? c),
  ];
  final FormSheetController controller = FormSheetController();
  final SheetFormValues? values = await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '还一笔',
      subtitle: name,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还款',
        emphasized: true,
        onTap: controller.submit,
      ),
    ),
    child: FormSheetContent(
      controller: controller,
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
        const SheetFormToggleItem(
          key: 'prepay',
          label: '这是主动提前还款 / 提前结清',
          initialValue: false,
          dividerAbove: true,
        ),
        if (!isInstallment) ...<SheetFormItem>[
          const SheetFormToggleItem(
            key: 'payCurrent',
            label: '先还完本期本金 + 利息 + 费用',
            initialValue: true,
            dividerAbove: true,
          ),
          const SheetFormToggleItem(
            key: 'hasPenalty',
            label: '本次有提前还款违约金',
            initialValue: false,
            dividerAbove: true,
          ),
        ],
        if (isInstallment) ...<SheetFormItem>[
          const SheetFormToggleItem(
            key: 'settleAll',
            label: '全额提前结清',
            initialValue: false,
            dividerAbove: true,
          ),
          SheetFormCustomItem(
            key: 'settleRule',
            label: '提前结清规则',
            initialValue: _kSettleRules.first,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzChoiceField(
              options: settleOptions,
              initial: _kSettleRules.first,
              onChanged: onChanged,
            ),
          ),
          const SheetFormSingleLineTextItem(
            key: 'ruleRatio',
            label: '比例（5% 填 0.05）',
            initialValue: '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SheetFormSingleLineTextItem(
            key: 'serviceFee',
            label: '另收服务费金额',
            initialValue: '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ],
      ],
    ),
  );
  if (values == null) return null;
  final double amount = double.tryParse(values.text('amount').trim()) ?? 0;
  if (amount <= 0) return null;
  final Object? rawAccount = values.raw('repayAccountId');
  final int? repayAccountId = rawAccount is int
      ? rawAccount
      : int.tryParse(rawAccount?.toString().trim() ?? '');
  return AzRepaySheetResult(
    amount: amount,
    repayAccountId: repayAccountId,
    prepay: values.flag('prepay'),
    payCurrentTerm: values.flag('payCurrent'),
    hasPenalty: values.flag('hasPenalty'),
    settleAll: values.flag('settleAll'),
    partialMode: 'B',
    settleRule: values.text('settleRule').trim().isEmpty
        ? null
        : values.text('settleRule').trim(),
    ruleRatio: double.tryParse(values.text('ruleRatio').trim()),
    serviceFee: double.tryParse(values.text('serviceFee').trim()),
  );
}

AzRecord? _findMain(AzData data, String side, int id) {
  final List<AzRecord> all = side == 'asset' ? data.assets : data.liabilities;
  for (final AzRecord r in all) {
    if (r.id == id) return r;
  }
  return null;
}

/// 策略字段 → 声明式表单项。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】按 AzFieldKind 分派控件：金额/整数/百分数走数字输入，日期走日历，外键走选择器，图标走网格。
/// 【使用限制】account 字段必须按 accountKinds 过滤真实账户；asset 字段必须按 assetKinds 过滤真实资产；不得退回文本输入。
/// 【入参与结果】收策略 / 主表与次表已有记录 / 账户列表 / 资产列表；返回 List<SheetFormItem>。
/// 【异常与调用方处理】不抛异常；未登记种类按穷尽 switch 在编译期报错。
List<SheetFormItem> _policyItems(
  AzTypePolicy policy,
  AzRecord? main,
  AzRecord? sub,
  List<AccountRecord> accounts,
  List<AzRecord> assets, {
  required bool allowDebit,
  required String debitLabel,
  required AzEntryMode? mode,
  required bool debitModeOn,
  required ValueChanged<bool> onDebitChanged,
}) {
  final List<SheetFormItem> items = <SheetFormItem>[];
  // 备注是次要内容，统一放最后，与账户侧表单「先主后次」同一口径；
  // 策略里 note 的登记顺序不动，只在渲染时排到当前模式可见字段末尾。
  final List<AzFieldSpec> visible = <AzFieldSpec>[
    for (final AzFieldSpec f in policy.fields)
      if (f.showsIn(mode) && f.column != 'note') f,
    for (final AzFieldSpec f in policy.fields)
      if (f.showsIn(mode) && f.column == 'note') f,
  ];
  for (final AzFieldSpec f in visible) {
    final AzRecord? r = f.onMain ? main : sub;
    final Object? initial = _initialOf(f, r, policy);
    final String label = f.label;
    switch (f.kind) {
      case AzFieldKind.text:
      case AzFieldKind.money:
      case AzFieldKind.integer:
      case AzFieldKind.percent:
        items.add(SheetFormSingleLineTextItem(
          key: f.column,
          label: label,
          isRequired: f.required,
          initialValue: initial is String ? initial : '',
          showClearButton: true,
          keyboardType: f.kind == AzFieldKind.text
              ? null
              : const TextInputType.numberWithOptions(decimal: true),
          validator: _validatorOf(f),
        ));
        break;
      case AzFieldKind.multiline:
        items.add(SheetFormMultiLineTextItem(
          key: f.column,
          label: label,
          isRequired: f.required,
          initialValue: initial is String ? initial : '',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ));
        break;
      case AzFieldKind.toggle:
        items.add(SheetFormToggleItem(
          key: f.column,
          label: label,
          isRequired: f.required,
          initialValue: initial == true,
        ));
        break;
      case AzFieldKind.choice:
        {
          final String choiceInitial = initial is String
              ? initial
              : (f.options.isEmpty ? '' : f.options.first.value);
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: f.required,
            initialValue: choiceInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzChoiceField(
              options: f.options,
              initial: choiceInitial,
              onChanged: onChanged,
            ),
          ));
          break;
        }
      case AzFieldKind.date:
        {
          final int? dateInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: f.required,
            initialValue: dateInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzDateField(initial: dateInitial, onChanged: onChanged),
          ));
          break;
        }
      case AzFieldKind.account:
        {
          final List<AccountRecord> accountScoped = f.accountKinds.isEmpty
              ? accounts
              : accounts
                  .where((AccountRecord a) =>
                      f.accountKinds.contains(a.kind.dbValue))
                  .toList(growable: false);
          final int? accountInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: f.required,
            initialValue: accountInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzAccountField(
              accounts: accountScoped,
              initial: accountInitial,
              onChanged: onChanged,
              allowEmpty: !f.required,
            ),
          ));
          break;
        }
      case AzFieldKind.asset:
        {
          final List<AzRecord> assetScoped = f.assetKinds.isEmpty
              ? assets
              : assets
                  .where((AzRecord a) =>
                      f.assetKinds.contains(a.text('asset_class')))
                  .toList(growable: false);
          final int? assetInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: f.required,
            initialValue: assetInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzAssetField(
              assets: assetScoped,
              initial: assetInitial,
              onChanged: onChanged,
            ),
          ));
          break;
        }
      case AzFieldKind.icon:
        {
          final String iconInitial =
              initial is String ? initial : policy.iconKey;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: f.required,
            initialValue: iconInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzIconField(initial: iconInitial, onChanged: onChanged),
          ));
          break;
        }
    }
    // 开关紧跟「绑定账户」下方：位置由策略的 debitAccountColumn 决定，
    // 页面不按类型 code 写 if/else。
    if (allowDebit && f.column == policy.debitAccountColumn) {
      items.add(SheetFormToggleItem(
        key: _kDebitKey,
        label: debitLabel,
        initialValue: debitModeOn,
        onChanged: onDebitChanged,
        infoMessage: policy.buyMode?.debitTip,
      ));
    }
  }
  return items;
}

/// 扣款金额在界面上怎么称呼：优先用该列表单字段的 label，
/// 汇总列（total_cost）不在 fields 里就退回类型的金额口径。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】给「是否扣款」开关生成不误导的金额文案（房产说「购入金额」而不是「当前估值」）。
/// 【使用限制】只读；不抛异常。
/// 【入参与结果】收策略；返回 String。
/// 【异常与调用方处理】不抛异常；无匹配字段时返回 amountLabel。
String _debitAmountLabel(AzTypePolicy policy) {
  final String? fromBuy = policy.buyMode?.debitAmountLabel;
  if (fromBuy != null) return fromBuy;
  for (final AzFieldSpec f in policy.fields) {
    if (f.column == policy.debitAmountColumn) return f.label;
  }
  return policy.amountLabel;
}

/// 已有记录 → 控件初值；新建时取策略默认值（起始日取今天）。
Object? _initialOf(AzFieldSpec f, AzRecord? r, AzTypePolicy policy) {
  if (r == null) {
    return switch (f.kind) {
      AzFieldKind.toggle => f.defaultValue == '1',
      AzFieldKind.icon => f.defaultValue ?? policy.iconKey,
      AzFieldKind.choice =>
        f.defaultValue ?? (f.options.isEmpty ? '' : f.options.first.value),
      AzFieldKind.date => _defaultMs(f.column),
      AzFieldKind.account || AzFieldKind.asset => null,
      AzFieldKind.text ||
      AzFieldKind.multiline ||
      AzFieldKind.money ||
      AzFieldKind.integer ||
      AzFieldKind.percent =>
        f.defaultValue ?? '',
    };
  }
  return switch (f.kind) {
    AzFieldKind.date =>
      r.intOf(f.column) > 0 ? r.intOf(f.column) : null,
    AzFieldKind.account || AzFieldKind.asset =>
      r.intOf(f.column) > 0 ? r.intOf(f.column) : null,
    AzFieldKind.toggle => r.intOf(f.column) == 1,
    AzFieldKind.percent => _percentText(r.money(f.column)),
    AzFieldKind.integer => r.intOf(f.column) == 0
        ? (f.defaultValue ?? '')
        : r.intOf(f.column).toString(),
    AzFieldKind.icon => r.text(f.column).isEmpty ||
            !azIconChoices.containsKey(r.text(f.column))
        ? policy.iconKey
        : r.text(f.column),
    AzFieldKind.text ||
    AzFieldKind.multiline ||
    AzFieldKind.money ||
    AzFieldKind.choice =>
      r.text(f.column),
  };
}

/// 「起始 / 借出 / 购入」默认今天；到期日默认不选，避免填出一个假的到期时间。
int? _defaultMs(String column) {
  if (column != 'start_date' &&
      column != 'lent_at' &&
      column != 'bought_at') {
    return null;
  }
  final DateTime now = DateTime.now();
  return DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
}

/// 小数 0.05 → 界面上的 5；去掉尾部多余的零。
String _percentText(double v) {
  final String s = (v * 100).toStringAsFixed(4);
  return s.contains('.')
      ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : s;
}

/// 必填与格式校验：名称非空、必填金额大于 0、百分数不小于 0、整数为非负整数。
/// 表单即时查重：同类型 + 同代码已存在就拒绝新增（软删行已被 loadAll 过滤）。
/// 归档行给恢复路径，未归档行引导到该资产下再次买入；写入口另有事务内断言兜底。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】从内存快照查重，只做即时提示，不写库。
/// 【使用限制】只对 codeUnique=true 的类型调用；编辑态不做这一步（写入口排除自身后校验）。
/// 【入参与结果】收 data / spec / 已 trim 的 code；无返回值，命中即抛 ArgumentError。
/// 【异常与调用方处理】命中抛 ArgumentError，FormSheetContent 保留弹窗并提示。
void _assertCodeUniqueInMemory(AzData data, AzTypeSpec spec, String code) {
  for (final AzRecord r in data.rowsOf(spec.subTable)) {
    if (r.text('code').trim() != code) continue;
    final int id = r.intOf('asset_id');
    if (id <= 0) continue;
    AzRecord? main;
    for (final AzRecord m in data.assets) {
      if (m.id == id && m.text('asset_class') == spec.code) {
        main = m;
        break;
      }
    }
    // 主表已软删 / 不属于本类型：不占位。
    if (main == null) continue;
    final String name =
        main.text('name').isEmpty ? '该记录' : main.text('name');
    if (main.boolOf('archived')) {
      throw ArgumentError('代码 $code 对应的「$name」已归档，'
          '可在首页「已归档资产」恢复后继续买入，不需要新增');
    }
    throw ArgumentError(
        '代码 $code 已有「$name」，请到该资产下再次买入，不能用新增');
  }
}

String? Function(String)? _validatorOf(AzFieldSpec f) {
  return (String v) {
    final String s = v.trim();
    if (f.required && s.isEmpty) return '${f.label}必填';
    if (s.isEmpty) return null;
    if (f.kind == AzFieldKind.money || f.kind == AzFieldKind.percent) {
      final double? d = double.tryParse(s);
      if (d == null || d < 0) return '请填不小于 0 的数字';
      if (f.required && f.kind == AzFieldKind.money && d <= 0) {
        return '${f.label}必须大于 0';
      }
      // 留空写 NULL 的列，填了值就必须 > 0，否则照样触发 CHECK 约束。
      if (f.emptyAsNull && f.kind == AzFieldKind.money && d <= 0) {
        return '${f.label}须大于 0，或留空';
      }
      return null;
    }
    if (f.kind == AzFieldKind.integer) {
      final int? i = int.tryParse(s);
      if (i == null || i < 0) return '请填非负整数';
    }
    return null;
  };
}

/// 表单值 → 写库 Map：按字段所属表分成主表 / 次表两份。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】金额写 String、整数写 int、百分数 /100 写 REAL、日期写毫秒、外键写 id 或 null、开关写 0/1；emptyAsNull 列留空写 NULL；按 mode 只收集已显示的字段。
/// 【使用限制】不在这里做业务计算；判别列与系统列由 AzWriteController 补，不得出现在本方法返回值里。
/// 【入参与结果】收策略与表单值；返回 AzEntryDraft。
/// 【异常与调用方处理】不抛异常；非法数字按 0 / '0' 兜底，由业务层拒绝保存。
AzEntryDraft _collectPolicy(
  AzTypePolicy policy,
  SheetFormValues values, {
  bool debitFromAccount = false,
  AzEntryMode? mode,
}) {
  final Map<String, Object?> main = <String, Object?>{};
  final Map<String, Object?> sub = <String, Object?>{};
  // 只收集当前模式下真正出现过的字段；没显示的列不写，DDL DEFAULT 生效。
  for (final AzFieldSpec f in policy.fields) {
    if (!f.showsIn(mode)) continue;
    final Map<String, Object?> target = f.onMain ? main : sub;
    final Object? raw = values.raw(f.column);
    final String text = values.text(f.column).trim();
    switch (f.kind) {
      case AzFieldKind.percent:
        final double? d = double.tryParse(text);
        target[f.column] = d == null ? 0.0 : d / 100.0;
        break;
      case AzFieldKind.date:
        target[f.column] = raw is int ? raw : 0;
        break;
      case AzFieldKind.account:
      case AzFieldKind.asset:
        target[f.column] = raw is int ? raw : null;
        break;
      case AzFieldKind.toggle:
        target[f.column] = values.flag(f.column) ? 1 : 0;
        break;
      case AzFieldKind.integer:
        target[f.column] = int.tryParse(text) ?? 0;
        break;
      case AzFieldKind.money:
        // DDL「可空但必须 > 0」的列：留空写 NULL 才合法，写 '0' 会被 CHECK 拒绝。
        target[f.column] = text.isEmpty
            ? (f.emptyAsNull ? null : '0')
            : text;
        break;
      case AzFieldKind.choice:
        target[f.column] = text.isEmpty
            ? (f.defaultValue ??
                (f.options.isEmpty ? '' : f.options.first.value))
            : text;
        break;
      case AzFieldKind.icon:
        target[f.column] =
            text.isEmpty ? (f.defaultValue ?? policy.iconKey) : text;
        break;
      case AzFieldKind.text:
      case AzFieldKind.multiline:
        target[f.column] = text;
        break;
    }
  }
  return AzEntryDraft(
    mainValues: main,
    subValues: sub,
    debitFromAccount: debitFromAccount,
  );
}

Future<void> showAzDeleteSheet(
  BuildContext context, {
  required String name,
  required Future<void> Function() onDelete,
}) async {
  await AppSheetShell.show<void>(
      context,
      header: const SheetHeader(
        title: '删除记录',
        centered: true,
        leading: SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '删除「$name」？',
        description: _kDeleteDesc,
        secondaryLabel: '取消',
        primaryLabel: '确认删除',
        icon: AppIcons.trash,
        intent: SheetIntent.danger,
        footnote: '删除后进入回收站，30 天内可恢复。',
        onPrimaryAsync: () async {
          await onDelete();
        },
      ),
  );
}
