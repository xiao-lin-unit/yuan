part of '../account_sheets.dart';
Future<void> showAccountEditorSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  required CreditCardAccountController credit,
  required AccountKind kind,
  AccountRecord? account,
}) async {
  final AccountRecord? editing = account;
  final formController = FormSheetController();

  // 可见支出分类，给「绑定用途」的分类网格选择器用（3.5，受限账户专属）。
  final List<CategoryPick<Object>> bindingPicks = expenseCategoryPicks(context);

  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: editing == null ? '新增${kind.label}' : '编辑账户',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '保存',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _saveAccount(
        savings: savings,
        credit: credit,
        kind: kind,
        editing: editing,
        values: values,
      ),
      items: <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: 'name',
          label: '账户名称',
          isRequired: true,
          initialValue: editing?.name ?? '',
          maxLength: _kNameMaxLength,
          showClearButton: true,
          validator: (String value) {
            final String name = value.trim();
            if (name.isEmpty || name.length > _kNameMaxLength) {
              return '名称长度需为 1 ~ $_kNameMaxLength 个字符';
            }
            if (catalog.nameExists(name, excludeId: editing?.id)) {
              return '账户「$name」已存在';
            }
            return null;
          },
        ),

        // 具体类型：候选按类别写死（AccountType.allowedTypesFor）。
        // 信用卡候选里没有「其他」，其他资金账户候选里没有任何信用形态。
        SheetFormCustomItem(
          key: 'type',
          label: '具体类型',
          isRequired: true,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _TypeField(
            kind: kind,
            initial: editing?.type ?? AccountType.defaultTypeFor(kind),
            onChanged: onChanged,
          ),
        ),

        // ── 储蓄类专属：开户余额 / 投资账户期初、受限开关与绑定用途 ──
        // 【本轮】K4 新增时录「可用金额」（用户此前已在使用的账户里真实
        // 有多少钱）+ 可选「转入金额」；两者都只在新建时出现，编辑态不显示，
        // 避免破坏「期初 + Σ流水 = 余额」恒等式。
        if (kind != AccountKind.credit) ...<SheetFormItem>[
          if (editing == null) ...<SheetFormItem>[
            SheetFormSingleLineTextItem(
              key: 'initial',
              label: kind == AccountKind.investment ? '可用金额' : '余额',
              initialValue: '0',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (String value) =>
                  (double.tryParse(value.trim()) ?? -1) < 0
                      ? '金额不得为负数'
                      : null,
            ),
            // 契-15：不填则净转入额 = 可用金额；填了就用填入值。
            if (kind == AccountKind.investment)
              SheetFormSingleLineTextItem(
                key: 'transferIn',
                label: '转入金额',
                initialValue: '',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (String value) {
                  final String t = value.trim();
                  if (t.isEmpty) return null;
                  final double? v = double.tryParse(t);
                  return (v == null || v < 0) ? '转入金额不得为负数' : null;
                },
              ),
          ],
          if (kind == AccountKind.restricted) ...<SheetFormItem>[
            SheetFormCustomItem(
              key: 'bindings',
              label: '绑定支出类型',
              initialValue: editing == null
                  ? const <Object>{}
                  : Set<Object>.from(catalog.bindingsOf(editing.id!)),
              builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                  _BindingPickerField(
                picks: bindingPicks,
                initial: editing == null
                    ? const <Object>{}
                    : Set<Object>.from(catalog.bindingsOf(editing.id!)),
                onChanged: onChanged,
              ),
            ),
          ],
          // is_liquid 由策略决定：K3/K4 默认否、不可修改，表单不再渲染开关。
          // if (kind == AccountKind.restricted ||
          //     kind == AccountKind.investment)
          //   const SheetFormNoteItem(
          //     key: 'isLiquidHint',
          //     text: _kIsLiquidHint,
          //     align: TextAlign.start,
          //   ),
        ],

        // ── 信用卡专属：额度、账单周期、关联还款卡 ──────────────────
        if (kind == AccountKind.credit) ...<SheetFormItem>[
          SheetFormSingleLineTextItem(
            key: 'limit',
            label: '总额度',
            isRequired: true,
            initialValue: editing?.creditLimit?.toStringAsFixed(0) ?? '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (String v) =>
                (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
          ),
          SheetFormSingleLineTextItem(
            key: 'statementDay',
            label: '账单日（1 ~ 31）',
            isRequired: true,
            initialValue: '${editing?.statementDay ?? 5}',
            keyboardType: TextInputType.number,
            validator: (String v) => _dayError(v, '账单日'),
          ),
          SheetFormSingleLineTextItem(
            key: 'dueDay',
            label: '还款日（1 ~ 31）',
            isRequired: true,
            initialValue: '${editing?.dueDay ?? 25}',
            keyboardType: TextInputType.number,
            validator: (String v) => _dayError(v, '还款日'),
          ),
          // 关联还款储蓄卡：还款表单的默认来源。
          SheetFormCustomItem(
            key: 'repayTo',
            label: '还款账户',
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                _AccountPickerField(
              accounts: catalog.all
                  .where((AccountRecord r) =>
                      r.kind == AccountKind.liquid &&
                      !r.isDeleted &&
                      !r.archived)
                  .toList(growable: false),
              initialId: editing?.repayAccountId,
              onChanged: onChanged, hint: '',
            ),
          ),
        ],

        // 备注是次要内容，统一放最后：先主后次（名称 / 具体类型 /
        // 各类型专属核心字段 / 绑定用途 / 说明），最后才是可填可不填的备注。
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
        ),
      ],
    ),
  );
}

/// ① 账户间资金转移记录（3.7）——按方向拆成「转入 / 转出」两个入口。
///
/// 【策略模式】固定端、候选项、入口文案全部由 `AccountKindPolicy` 决定：
///   · 转入：默认**转入账户**是当前账户，不可修改，只选转出账户；
///   · 转出：默认**转出账户**是当前账户，不可修改，只选转入账户
///     （K3 / K4 的转出在界面上叫「提现」）。
/// 候选只列策略允许的类别；两端最终统一交给
/// [SavingsAccountController.transfer]（**同一个接口**），由
/// `AccountKindPolicies.of(kind).validateTransfer` 做转账前的类别校验。
/// 这样页面、Controller、DDL 三处不会各写一份「哪类能转到哪类」。
///
/// 【同一功能一个入口】K1 可转出到 K1/K3/K4；K3、K4 只能「提现」到 K1；
/// 信用卡不参与（策略 `supportsTransfer=false`）。新增类别只改策略文件。
Future<void> _saveAccount({
  required SavingsAccountController savings,
  required CreditCardAccountController credit,
  required AccountKind kind,
  required AccountRecord? editing,
  required SheetFormValues values,
}) async {
  // 历史脏数据兜底：v4 曾允许任意形态与类别组合，若旧记录的形态不在
  // 当前类别清单里，回退到该类别默认形态，而不是把错配值塞进下拉。
  // 这一步在提交环节也做一次，保证用户没动下拉时同样合法。
  AccountType type = values.raw('type') as AccountType? ??
      editing?.type ??
      AccountType.defaultTypeFor(kind);
  if (!type.supports(kind)) type = AccountType.defaultTypeFor(kind);

  if (kind == AccountKind.credit) {
    await _saveCreditCard(
      credit: credit,
      editing: editing,
      values: values,
      type: type,
    );
    return;
  }
  await _saveSavings(
    savings: savings,
    kind: kind,
    editing: editing,
    values: values,
    type: type,
  );
}

Future<void> _saveSavings({
  required SavingsAccountController savings,
  required AccountKind kind,
  required AccountRecord? editing,
  required SheetFormValues values,
  required AccountType type,
}) async {
  // 【本轮】K1/K3/K4 都读「期初金额」；K4 另有可选「转入金额」，
  // 留空时由 Controller 用期初可用金额兜底。
  final double initial =
      double.tryParse(values.text('initial').trim()) ??
          editing?.initialBalance ??
          0;
  final String transferInText = values.text('transferIn').trim();
  final double? openingTransferIn =
      kind == AccountKind.investment && editing == null
          ? (transferInText.isEmpty ? null : double.tryParse(transferInText))
          : null;
  // is_liquid 不再从表单读取：由 AccountKindPolicies.of(kind) 在 Controller
  // 里统一决定（K1 恒 true、K3/K4 恒 false，四类都不可修改）。
  await savings.save(
    id: editing?.id,
    kind: kind,
    type: type,
    name: values.text('name'),
    initialBalance: initial,
    openingTransferIn: openingTransferIn,
    note: values.text('note'),
    includeInNetWorth: editing?.includeInNetWorth ?? true,
    // 社保账户不可编辑绑定（3.5）：表单里标签仍可见（因为「具体类型」
    // 是运行时下拉），所以提交时按最终选中的形态清空，避免写出一条
    // 永远不会生效的绑定。Controller.save 里还有同样的硬校验。
    bindingIds: (kind == AccountKind.restricted &&
            type != AccountType.socialSecurity)
        ? values.tags('bindings').whereType<int>().toSet()
        : const <int>{},
  );
}

Future<void> _saveCreditCard({
  required CreditCardAccountController credit,
  required AccountRecord? editing,
  required SheetFormValues values,
  required AccountType type,
}) async {
  final double limit = double.tryParse(values.text('limit').trim()) ??
      editing?.creditLimit ??
      0;
  final int statementDay = int.tryParse(values.text('statementDay').trim()) ??
      editing?.statementDay ??
      5;
  final int dueDay = int.tryParse(values.text('dueDay').trim()) ??
      editing?.dueDay ??
      25;
  final int? repayTo =
      values.raw('repayTo') as int? ?? editing?.repayAccountId;

  await credit.save(
    id: editing?.id,
    type: type,
    name: values.text('name'),
    creditLimit: limit,
    statementDay: statementDay,
    dueDay: dueDay,
    repayAccountId: repayTo,
    // 界面暂不开放该字段，编辑时沿用旧值，避免被默认值悄悄覆盖。
    minPaymentRate: editing?.minPaymentRate ?? 0.1,
    note: values.text('note'),
  );
}

String? _dayError(String raw, String label) {
  final int? day = int.tryParse(raw.trim());
  if (day == null || day < 1 || day > 31) {
    return '请输入有效的$label（1 ~ 31）';
  }
  return null;
}

// ══════════════════════════════════════════════════════════════════
// 表单里的私有字段（只服务本文件，样式全走全局令牌）
// ══════════════════════════════════════════════════════════════════

/// 具体类型下拉：候选来自 [AccountType.allowedTypesFor] 的静态清单。
/// 【局部状态工作逻辑】选中值由本组件持有，点选后 `onChanged` 上抛给
/// FormSheetContent 统一收集；外层表单不额外持有 controller。
/// 【历史脏数据兜底】旧记录形态若已不在清单里（例如「其他资金账户 +
/// 信用卡」），直接回退到该类别默认形态，不再把错配值补进下拉候选 ——
/// 这正是本轮要求的「其他类型账户中将信用卡类型删除」。
/// 「绑定支出类型」表单字段：一行摘要 + 点开分类网格选择器。
///
/// 主表单不再把全部分类平铺；选择结果以 `Set<Object>` 写回表单值，
/// `_saveAccount` 仍用 `values.tags('bindings')` 读取，保存链路一行未改。