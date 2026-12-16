part of '../az_sheets.dart';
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
            // 历史补录必须给出真实入手日期：默认带出的是创建当天，
            // 清空后若放行会让封闭期与红利税持股时长按今天重算。
            if (buy != null) {
              final Object? startDate = v.raw('start_date');
              if (startDate is! int || startDate <= 0) {
                throw ArgumentError('请填写入手日期');
              }
            }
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
      isEdit: editId != null,
    ),
  );
  if (values == null) return null;
  final bool debit = allowDebit && values.flag(_kDebitKey);
  // 编辑时按补录口径（只显示成本单价、当前单价、持股数量），避免两套同列
  // 字段同时出现；新建按开关最终值分派模式。
  // 负债策略没有 buyMode：编辑时借 newBuy 当「非新增」标记，
  // 让 modes={backfill} 的期初快照字段只在新增表单出现。
  final AzEntryMode? mode = allowDebit
      ? (debit ? AzEntryMode.newBuy : AzEntryMode.backfill)
      : (policy.buyMode != null
          ? AzEntryMode.backfill
          : (editId != null ? AzEntryMode.newBuy : null));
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
    required this.isEdit,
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
  final bool isEdit;

  @override
  State<_AzEntryFormBody> createState() => _AzEntryFormBodyState();
}

class _AzEntryFormBodyState extends State<_AzEntryFormBody> {
  late bool _debitModeOn;
  late Map<String, bool> _toggleValues;

  @override
  void initState() {
    super.initState();
    _debitModeOn = widget.policy.debitDefaultOn;
    // 条件显隐字段依赖的 toggle 初值：编辑时从已有记录带出，新建取策略默认值。
    _toggleValues = <String, bool>{
      for (final AzFieldSpec f in widget.policy.fields)
        if (f.kind == AzFieldKind.toggle &&
            widget.policy.fields.any((AzFieldSpec g) =>
                g.visibleWhenToggle == f.column))
          f.column: _initialOf(f, f.onMain ? widget.main : widget.sub,
                  widget.policy) == true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final AzEntryMode? mode = widget.allowDebit
        ? (_debitModeOn ? AzEntryMode.newBuy : AzEntryMode.backfill)
        : (widget.policy.buyMode != null
            ? AzEntryMode.backfill
            : (widget.isEdit ? AzEntryMode.newBuy : null));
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
        toggleValues: _toggleValues,
        onToggleChanged: (String key, bool v) =>
            setState(() => _toggleValues[key] = v),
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