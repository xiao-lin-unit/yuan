import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../database/account/account_record.dart';
import '../../../database/account/credit_card_rule.dart';
import '../../../service/account_controller.dart';
import '../../../service/credit_card_account_controller.dart';
import '../../../service/core/account_kind_policy.dart';
import '../../../service/core/credit_statement_period.dart';
import '../../../service/savings_account_controller.dart';
import '../../../styles/app_decorations.dart';
import '../../../utils/money_format.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/sheet/app_sheet_shell.dart';
import 'package:yuan/components/sheet/contents/category_pick_adapter.dart';
import 'package:yuan/components/sheet/contents/category_picker_sheet_content.dart';
import 'package:yuan/components/sheet/contents/category_sheet_content.dart';
import 'package:yuan/components/sheet/contents/confirm_sheet_content.dart';
import 'package:yuan/components/sheet/contents/form_sheet_content.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import '../../../styles/app_typography.dart';
import '../../../styles/sheet_tokens.dart';

// ── 模块私有文案 / 校验上限（样式一律走全局令牌）────────────────
const String _kNameHint = '';
const int _kNameMaxLength = 12;
const String _kNumberError = '请输入大于 0 的数值';
const String _kIsLiquidHint =
    '其他资金账户 / 投资账户不计入可用余额（否），此值不可修改。';

/// 转账说明按「当前账户类别 + 方向」生成，候选范围与策略同源。
String _transferTipFor(AccountKindPolicy policy, bool isOutwards) {
  final String scope = (isOutwards
          ? policy.outgoingTargets
          : policy.incomingSources)
      .map(accountKindLabel)
      .join('、');
  return isOutwards
      ? '${policy.transferOutLabel}：当前账户固定为转出方，只可转入$scope账户。'
          '资金划转不计入收支，不影响本期结余。'
      : '转入：当前账户固定为转入方，只可从$scope账户转出。'
          '资金划转不计入收支，不影响本期结余。';
}
const String _kAdjustTip =
    '差额将记录为一条「调整」流水，不计入收支，可随时追溯核对。';
const String _kBindTip =
    '未选择表示不限制用途。绑定仅影响记账时的账户列表，为提示性约束，不作强制拦截。'
    '社保账户基本无法支取，不能绑定用途。';
const String _kCreditRuleTip =
    '信用卡记的是已用额度：消费记为出账（欠款增加），还款记为入账（欠款减少）。';
const String _kRepayTip =
    '本金 = 还款金额 − 利息，只按本金减少欠款；利息单独记为「借钱的成本」，'
    '是真花掉的钱。全额还清时利息填 0 即可。';
const String _kRepayInterestHint = '没有利息就填 0';
const String _kCardRulesTip =
    '这些只按你自己填的章程保存在本机，软件不联网查询，也不会拿它替银行算账单。'
    '完整的还款算法等「我欠的钱」做好后接入。';
const String _kCreditAdjustTip =
    '差额记为一条「调整」流水；额度不足或账单未同步时使用。';

/// ══════════════════════════════════════════════════════════════════
/// Sheet 组件使用契约（项目约定）在本模块的落点
/// ══════════════════════════════════════════════════════════════════
/// ① 修改 / 新增 → [FormSheetContent]：新增/编辑账户、转账、还款、
///    消费出账、余额调整、已用额度校准、调整额度、修改绑定用途、
///    填写信用卡章程（v8）；
/// ③ 确认操作 → [ConfirmSheetContent]：归档、恢复、删除；
/// ⑤ 带图标的类型选择 → [CategorySheetContent]：新增账户先选三大类。
/// **没有新建任何 `XxxAccountSheetContent` 业务包装组件**：所有表单都是
/// 本文件里一次 `items:` 声明，特殊控件只是 `SheetFormCustomItem.builder`
/// 里的私有字段（留在文件下半部分）。
///
/// 每个 form 型 Sheet 都与 `showEditProfileSheet` 逐行同构：new 一个
/// FormSheetController → header 的保存按钮接 `controller.submit` →
/// 同一个实例传给 FormSheetContent → await 壳的 show。
///
/// 【两个业务处理器的分派，本轮的硬规则】
///   · 流动资金 / 其他资金账户 → SavingsAccountController；
///   · 信用卡                 → CreditCardAccountController；
///   · 查询 / 归档 / 删除     → AccountController（共享账本）。
/// 储蓄类与信用卡的表单**不共用提交逻辑**：还款有独立表单，绝不把
/// 转账按方向拆成「转入 / 转出」两个入口，共用同一个 Controller 接口与
/// `AccountKindPolicy` 校验策略；信用卡还款仍是独立表单。
/// ══════════════════════════════════════════════════════════════════

/// ⑤ 新增账户第一步：选类型（三个彩色图标格，点击即选）。
Future<AccountKind?> showAccountKindPicker(BuildContext context) =>
    AppSheetShell.show<AccountKind>(
      context,
      header: const SheetHeader(
        title: '新增账户',
        subtitle: '请选择账户类别',
        centered: true,
        leading: SheetCloseButton(),
      ),
      child: CategorySheetContent<AccountKind>(
        categories: <SheetCategory<AccountKind>>[
          SheetCategory<AccountKind>(
            value: AccountKind.liquid,
            label: AccountKind.liquid.label,
            icon: AppIcons.accountBank,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.credit,
            label: AccountKind.credit.label,
            icon: AppIcons.accountCreditCard,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.restricted,
            label: AccountKind.restricted.label,
            icon: AppIcons.locked,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.investment,
            label: AccountKind.investment.label,
            icon: AppIcons.accountCash,
          ),
        ],
        allLabel: '全部类型',
        hint: '选择后仍可修改名称与图标。',
      ),
    );

/// ① 新增 / 编辑账户。**同一个 FormSheetContent**，但表单项与提交
/// 处理器按 [kind] 分开：储蓄类走 [savings]，信用卡走 [credit]。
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
          initialValue: editing?.name ?? '',
          hint: _kNameHint,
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
              hint: kind == AccountKind.investment
                  ? '账户里现有的钱，作为可用金额'
                  : '开户时的余额',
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
                hint: '选填；不填则与可用金额相同',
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
            const SheetFormNoteItem(
              key: 'bindTip',
              text: _kBindTip,
              align: TextAlign.start,
            ),
          ],
          // is_liquid 由策略决定：K3/K4 默认否、不可修改，表单不再渲染开关。
          if (kind == AccountKind.restricted ||
              kind == AccountKind.investment)
            const SheetFormNoteItem(
              key: 'isLiquidHint',
              text: _kIsLiquidHint,
              align: TextAlign.start,
            ),
        ],

        // ── 信用卡专属：额度、账单周期、关联还款卡 ──────────────────
        if (kind == AccountKind.credit) ...<SheetFormItem>[
          SheetFormSingleLineTextItem(
            key: 'limit',
            label: '总额度',
            initialValue: editing?.creditLimit?.toStringAsFixed(0) ?? '',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (String v) =>
                (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
          ),
          SheetFormSingleLineTextItem(
            key: 'statementDay',
            label: '账单日（1 ~ 31）',
            initialValue: '${editing?.statementDay ?? 5}',
            keyboardType: TextInputType.number,
            validator: (String v) => _dayError(v, '账单日'),
          ),
          SheetFormSingleLineTextItem(
            key: 'dueDay',
            label: '还款日（1 ~ 31）',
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
              hint: '可稍后补充',
              onChanged: onChanged,
            ),
          ),
          const SheetFormNoteItem(
            key: 'creditRuleTip',
            text: _kCreditRuleTip,
            align: TextAlign.start,
          ),
        ],

        // 备注是次要内容，统一放最后：先主后次（名称 / 具体类型 /
        // 各类型专属核心字段 / 绑定用途 / 说明），最后才是可填可不填的备注。
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
          hint: '',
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
Future<void> showAccountTransferSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  required AccountRecord account,
  required AccountTransferDirection direction,
}) async {
  final AccountKindPolicy policy = AccountKindPolicies.of(account.kind);
  if (!policy.supportsTransfer) {
    throw StateError('信用卡账户不参与账户转账，还款请使用还款功能');
  }
  final bool isOutwards =
      direction == AccountTransferDirection.outwards;
  final String actionLabel =
      isOutwards ? policy.transferOutLabel : policy.transferInLabel;
  final Set<AccountKind> allowed =
      isOutwards ? policy.outgoingTargets : policy.incomingSources;
  // 对手账户只列策略允许的类别；自己、已软删 / 已归档一律排除。
  final List<AccountRecord> candidates = catalog.all
      .where(
        (AccountRecord r) =>
            !r.isDeleted &&
            !r.archived &&
            r.id != account.id &&
            allowed.contains(r.kind),
      )
      .toList(growable: false);
  final formController = FormSheetController();

  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: actionLabel,
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认$actionLabel',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _transfer(
        savings: savings,
        values: values,
        account: account,
        direction: direction,
      ),
      items: <SheetFormItem>[
        // 固定端：只读展示 + initialValue 写入表单值，不提供下拉，不可修改。
        SheetFormCustomItem(
          key: isOutwards ? 'from' : 'to',
          label: isOutwards ? '转出账户' : '转入账户',
          initialValue: account.id,
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _FixedAccountField(account: account),
        ),
        // 活动端：只列策略允许的类别。
        SheetFormCustomItem(
          key: isOutwards ? 'to' : 'from',
          label: isOutwards ? '转入账户' : '转出账户',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _AccountPickerField(
            accounts: candidates,
            hint: '请选择${isOutwards ? '转入' : '转出'}账户',
            onChanged: onChanged,
          ),
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: isOutwards ? '$actionLabel金额' : '转入金额',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
          hint: isOutwards
              ? ''
              : '',
        ),
        SheetFormNoteItem(
          key: 'transferTip',
          text: _transferTipFor(policy, isOutwards),
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 信用卡「立即还款」：**独立表单，独立处理器**。
///
/// 不再是「预置转入账户的转账」：还款会同时减少来源储蓄账户余额与
/// 信用卡已用额度，两条流水用各自类别的规则，且金额不得超过已用额度。
Future<void> showAccountRepaySheet(
  BuildContext context, {
  required AccountController catalog,
  required CreditCardAccountController credit,
  required AccountRecord creditCard,
}) async {
  final formController = FormSheetController();
  final List<AccountRecord> sources = catalog.all
      .where((AccountRecord r) =>
          r.kind == AccountKind.liquid && !r.isDeleted && !r.archived)
      .toList(growable: false);
  final double used = creditCard.balance;
  // 本期应还（G9 / 契-13）：打开时现算的展示值，不落表、不预生成计划行。
  // 取数失败不让弹层打不开，退化成「按当前累计欠款」的旧行为。
  CreditStatementDue? due;
  try {
    due = await credit.statementDue(creditCard.id!);
  } on Object {
    due = null;
  }
  final double suggestedAmount = due == null
      ? used
      : (due.remaining > 0 && due.remaining < used ? due.remaining : used);

  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '${creditCard.name} 还款',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认还款',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => _repay(
        credit: credit,
        creditCard: creditCard,
        values: values,
      ),
      items: <SheetFormItem>[
        if (due != null)
          SheetFormNoteItem(
            key: 'statementDue',
            text: '本期应还 ${MoneyFormat.yuan(due.billed)} · '
                '账单周期 ${due.period.label} · '
                '出账后已还 ${MoneyFormat.yuan(due.paidSinceStatement)} · '
                '剩余待还 ${MoneyFormat.yuan(due.remaining)}。'
                '按本地流水现算，以银行账单为准。',
            align: TextAlign.start,
          ),
        SheetFormNoteItem(
          key: 'cardInfo',
          text: '当前已用 ${MoneyFormat.yuan(used)} · '
              '账单日每月 ${creditCard.statementDay ?? "—"} 日 · '
              '还款日每月 ${creditCard.dueDay ?? "—"} 日 · '
              '最低还款约 ${MoneyFormat.yuan0(used * creditCard.minPaymentRate)}',
          align: TextAlign.start,
        ),
        SheetFormCustomItem(
          key: 'from',
          label: '还款来源',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _AccountPickerField(
            accounts: sources,
            initialId: creditCard.repayAccountId,
            hint: '请选择流动资金账户',
            onChanged: onChanged,
          ),
        ),
        // 本息合计：允许大于当前已用额度（差额就是利息），所以这里
        // 不再拿 used 做上限；真正的交叉校验在 _repay / Controller.repay
        // （validator 只能看到自己这一项，拿不到利息字段的值）。
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '还款金额',
          initialValue: suggestedAmount > 0
              ? suggestedAmount.toStringAsFixed(2)
              : '',
          hint: '从储蓄卡一共出去的钱（本息合计），已带出本期剩余待还',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormSingleLineTextItem(
          key: 'interest',
          label: '其中利息',
          initialValue: '0',
          hint: _kRepayInterestHint,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) {
            final double? n = double.tryParse(v.trim());
            if (n == null) return _kNumberError;
            if (n < 0) return '利息不得为负数';
            return null;
          },
        ),
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
          hint: '',
        ),
        const SheetFormNoteItem(
          key: 'repayTip',
          text: _kRepayTip,
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 信用卡消费出账：direction = out，credit 规则下已用额度增加。
Future<void> showAccountCreditSpendSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '消费出账',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => credit.spend(
        accountId: account.id!,
        amount: double.tryParse(values.text('amount').trim()) ?? 0,
        note: values.text('note'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'available',
          text: '当前已用 ${MoneyFormat.yuan(account.balance)} · '
              '可用 ${MoneyFormat.orDash(account.availableCredit)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'amount',
          label: '消费金额',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        const SheetFormSingleLineTextItem(
          key: 'note',
          label: '备注',
          hint: '',
        ),
        const SheetFormNoteItem(
          key: 'creditRuleTip',
          text: _kCreditRuleTip,
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 储蓄类余额调整（3.8：必须填原因、留痕）。
Future<void> showAccountAdjustSheet(
  BuildContext context, {
  required SavingsAccountController savings,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: account.kind == AccountKind.investment
          ? '可用金额调整'
          : '余额调整',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认调整',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => savings.adjustBalance(
        accountId: account.id!,
        actualBalance:
            double.tryParse(values.text('actual').trim()) ?? account.balance,
        reason: values.text('reason'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'current',
          text: account.kind == AccountKind.investment
              ? '当前可用金额：${MoneyFormat.yuan(account.balance)}'
              : '当前余额：${MoneyFormat.yuan(account.balance)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'actual',
          label: '实际余额',
          initialValue: account.balance.toStringAsFixed(0),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              double.tryParse(v.trim()) == null ? _kNumberError : null,
        ),
        SheetFormMultiLineTextItem(
          key: 'reason',
          label: '调整原因',
          hint: '',
          minLines: 2,
          maxLines: 2,
          showCounter: false,
          validator: (String v) =>
              v.trim().isEmpty ? '请填写调整原因，便于后续核对' : null,
        ),
        const SheetFormNoteItem(
          key: 'adjustTip',
          text: _kAdjustTip,
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 信用卡「已用额度校准」：**独立表单**，与储蓄类余额调整分开。
/// 差额 > 0 记出账、差额 < 0 记入账，方向判断与储蓄类相反。
Future<void> showAccountCreditAdjustSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '已用额度校准',
      centered: true,
      leading: const SheetCancelAction(),
      trailing: SheetTextAction(
        label: '确认校准',
        emphasized: true,
        onTap: formController.submit,
      ),
    ),
    child: FormSheetContent(
      controller: formController,
      onSubmit: (SheetFormValues values) => credit.adjustUsedAmount(
        accountId: account.id!,
        actualUsed:
            double.tryParse(values.text('actual').trim()) ?? account.balance,
        reason: values.text('reason'),
      ),
      items: <SheetFormItem>[
        SheetFormNoteItem(
          key: 'current',
          text: '当前已用额度：${MoneyFormat.yuan(account.balance)}',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'actual',
          label: '实际已用额度',
          initialValue: account.balance.toStringAsFixed(0),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              double.tryParse(v.trim()) == null ? _kNumberError : null,
        ),
        SheetFormMultiLineTextItem(
          key: 'reason',
          label: '校准原因',
          hint: '',
          minLines: 2,
          maxLines: 2,
          showCounter: false,
          validator: (String v) =>
              v.trim().isEmpty ? '请填写校准原因，便于后续核对' : null,
        ),
        const SheetFormNoteItem(
          key: 'creditAdjustTip',
          text: _kCreditAdjustTip,
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 调整信用卡额度（只改属性，不写流水）。
Future<void> showAccountCreditLimitSheet(
  BuildContext context, {
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '调整额度',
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
      onSubmit: (SheetFormValues values) => credit.setCreditLimit(
        account.id!,
        double.tryParse(values.text('limit').trim()) ?? 0,
      ),
      items: <SheetFormItem>[
        SheetFormSingleLineTextItem(
          key: 'limit',
          label: '信用额度',
          initialValue: account.creditLimit?.toStringAsFixed(0) ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (String v) =>
              (double.tryParse(v.trim()) ?? 0) <= 0 ? _kNumberError : null,
        ),
        SheetFormNoteItem(
          key: 'used',
          text: '当前已用 ${MoneyFormat.yuan0(account.balance)}，'
              '可用额度将自动重新计算。',
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 填写信用卡章程（3.4 新增十项，v8 一对一附属表）。
///
/// 【为什么单独一张 Sheet 而不是塞进新增账户表单】章程是「按这张卡
/// 自己的章程填」的补充信息，开户时一个字段都不用填；用户看到账单后
/// 才想起来补。按项目「一个功能只在一个地方出现」原则，唯一入口放在
/// 信用卡详情页的悬浮按钮，账户编辑表单不重复出现。
///
/// 【静态优先】初值从共享账本 `catalog.cardRulesOf` 的内存快照同步取，
/// 不用 FutureBuilder、不额外查库；写成功后 `saveRules` 会 refresh，
/// 同一份快照自动更新，提醒条里的估算也随之重建。
Future<void> showAccountCardRulesSheet(
  BuildContext context, {
  required AccountController catalog,
  required CreditCardAccountController credit,
  required AccountRecord account,
}) async {
  final formController = FormSheetController();
  final CreditCardRule rule = catalog.cardRulesOf(account.id!);
  await AppSheetShell.show<SheetFormValues>(
    context,
    header: SheetHeader(
      title: '${account.name} 章程',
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
      onSubmit: (SheetFormValues values) => _saveCardRules(
        credit: credit,
        accountId: account.id!,
        previous: rule,
        values: values,
      ),
      items: <SheetFormItem>[
        const SheetFormNoteItem(
          key: 'rulesIntro',
          text: '这些只在这张卡上生效，留空表示还没填。',
          align: TextAlign.start,
        ),
        SheetFormSingleLineTextItem(
          key: 'bookingDay',
          label: '记账日（1 ~ 31）',
          initialValue: rule.bookingDay == null ? '' : '${rule.bookingDay}',
          keyboardType: TextInputType.number,
          validator: (String v) => _optionalDayError(v, '记账日'),
        ),
        SheetFormSingleLineTextItem(
          key: 'interestFreeDays',
          label: '免息期天数',
          initialValue: rule.interestFreeDays == null
              ? ''
              : '${rule.interestFreeDays}',
          keyboardType: TextInputType.number,
          validator: (String v) =>
              _optionalNonNegativeIntError(v, '免息期天数'),
        ),
        SheetFormSingleLineTextItem(
          key: 'minPaymentRule',
          label: '最低还款规则',
          initialValue: rule.minPaymentRule,
          hint: '例如：账单金额的 10%',
        ),
        SheetFormSingleLineTextItem(
          key: 'dailyRate',
          label: '日利率',
          initialValue:
              rule.dailyRate == null ? '' : rule.dailyRate.toString(),
          hint: '小数，例如 0.0005 表示万分之五',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _optionalRateError,
        ),
        SheetFormCustomItem(
          key: 'interestMethod',
          label: '计息方式',
          builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
              _InterestMethodField(
            initial: rule.interestMethod,
            onChanged: onChanged,
          ),
        ),
        SheetFormToggleItem(
          key: 'monthlyCompound',
          label: '按月复利',
          initialValue: rule.monthlyCompound,
        ),
        SheetFormSingleLineTextItem(
          key: 'gracePeriodDays',
          label: '容时天数',
          initialValue: '${rule.gracePeriodDays}',
          keyboardType: TextInputType.number,
          validator: (String v) =>
              _optionalNonNegativeIntError(v, '容时天数'),
        ),
        SheetFormSingleLineTextItem(
          key: 'graceAmount',
          label: '容差金额',
          initialValue: '${rule.graceAmount}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _optionalMoneyError,
        ),
        SheetFormToggleItem(
          key: 'cashAdvanceInterestFree',
          label: '取现免息',
          initialValue: rule.cashAdvanceInterestFree,
        ),
        SheetFormSingleLineTextItem(
          key: 'installmentFeeRule',
          label: '分期手续费规则',
          initialValue: rule.installmentFeeRule,
          hint: '例如：每期 0.6%',
        ),
        SheetFormSingleLineTextItem(
          key: 'lateFeeRule',
          label: '违约金规则',
          initialValue: rule.lateFeeRule,
        ),
        SheetFormSingleLineTextItem(
          key: 'rulesNote',
          label: '备注',
          initialValue: rule.note,
        ),
        const SheetFormNoteItem(
          key: 'rulesTip',
          text: _kCardRulesTip,
          align: TextAlign.start,
        ),
      ],
    ),
  );
}

/// ① 修改其他资金账户的绑定用途（3.5）。
///
/// 【社保三道锁的第 ① 道在详情页（不显示入口）】这里是防御：万一有人
/// 误调用，也不弹一个「保存后会被 Controller 拒绝」的无效表单。
Future<void> showAccountBindingsSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  required AccountRecord account,
}) async {
  // 社保账户基本无法支取（3.5），不允许打开这个编辑器。
  // 详情页已经不显示入口，这里是第二层防御；Controller.setBindings
  // 还有第三层硬校验，三层都不写无效绑定。
  if (account.type == AccountType.socialSecurity) {
    throw StateError('社保账户不能绑定支出类型');
  }
  final List<CategoryPick<Object>> picks = expenseCategoryPicks(context);
  final Set<Object> initial =
      Set<Object>.from(catalog.bindingsOf(account.id!));
  // 与「新增账户」的绑定字段共用同一个类型选择组件：不再把全部分类
  // 平铺成一列标签，点选在 4 列图标网格里完成，取消不改库。
  // 绑定是**多选**，显式传 mode，避免组件默认口径将来变化时踩空。
  final Set<Object>? result = await CategoryPickerSheetContent.show<Object>(
    context,
    items: picks,
    initialSelected: initial,
    mode: CategoryPickMode.multiple,
    title: '可支付支出类型',
    hint: _kBindTip,
  );
  if (result == null) return;
  await savings.setBindings(account.id!, result.whereType<int>().toSet());
}

/// ③ 归档 / 恢复账户（3.7）。写库成功才关弹层。
/// 只改标记、不写流水，属共享账本的通用记录维护。
Future<void> showAccountArchiveSheet(
  BuildContext context, {
  required AccountController catalog,
  required AccountRecord account,
  required bool archive,
}) async {
  await AppSheetShell.show<void>(
    context,
    header: SheetHeader(
      title: archive ? '归档账户' : '恢复账户',
      centered: true,
      leading: const SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title:
          archive ? '确认归档「${account.name}」？' : '确认恢复「${account.name}」？',
      description: archive
          ? '归档后该账户不再显示于日常列表，历史流水完整保留，可随时恢复。'
          : '恢复后该账户将重新显示于账户页，历史流水保持不变。',
      secondaryLabel: '取消',
      primaryLabel: archive ? '确认归档' : '确认恢复',
      icon: archive ? AppIcons.archive : AppIcons.unarchive,
      intent: SheetIntent.warning,
      footnote: '该操作可随时撤销。',
      onPrimaryAsync: () => catalog.setArchived(account.id!, archive),
    ),
  );
}

/// ③ 删除账户（3.8 先数流水再提示；10.7 进回收站 30 天）。
Future<void> showAccountDeleteSheet(
  BuildContext context, {
  required AccountController catalog,
  required AccountRecord account,
}) async {
  final int entries = await catalog.countEntries(account.id!);
  if (!context.mounted) return;
  await AppSheetShell.show<void>(
    context,
    header: SheetHeader(
      title: '删除账户',
      centered: true,
      leading: const SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title: '删除「${account.name}」？',
      description: '该账户下共有 $entries 笔记录。删除后记录仍将保留，'
          '但不再关联该账户。',
      secondaryLabel: '取消',
      primaryLabel: '确认删除',
      icon: AppIcons.trash,
      intent: SheetIntent.danger,
      footnote: '删除后将进入回收站，30 天内可恢复。',
      onPrimaryAsync: () => catalog.delete(account.id!),
    ),
  );
}

// ══════════════════════════════════════════════════════════════════
// 提交逻辑：储蓄类与信用卡**分开**，两条路径不共用任何实现
// ══════════════════════════════════════════════════════════════════

/// 表单值 → 两个业务处理器之一。工作逻辑：按 key 取值 → 按类别分派 →
/// `await 处理器.save` → 成功才由公共组件关闭弹层；抛异常则提示且保持打开。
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

Future<void> _transfer({
  required SavingsAccountController savings,
  required SheetFormValues values,
  required AccountRecord account,
  required AccountTransferDirection direction,
}) async {
  final int? from = values.raw('from') as int?;
  final int? to = values.raw('to') as int?;
  final bool isOutwards =
      direction == AccountTransferDirection.outwards;
  if (from == null || to == null) {
    throw StateError('请选择${isOutwards ? '转入' : '转出'}账户');
  }
  // 固定端不可修改：即使有人手改了表单值，也在这里挡回去。
  final int? fixed = isOutwards ? from : to;
  if (fixed != account.id) {
    throw StateError('当前账户固定为${isOutwards ? '转出' : '转入'}方，不可修改');
  }
  // 同一个接口：类别校验由 SavingsAccountController 内的策略完成。
  await savings.transfer(
    fromId: from,
    toId: to,
    amount: double.tryParse(values.text('amount').trim()) ?? 0,
    note: values.text('note'),
  );
}

Future<void> _repay({
  required CreditCardAccountController credit,
  required AccountRecord creditCard,
  required SheetFormValues values,
}) async {
  final int? from = values.raw('from') as int? ??
      creditCard.repayAccountId;
  if (from == null) throw StateError('请选择还款来源账户');
  final double amount =
      double.tryParse(values.text('amount').trim()) ?? 0;
  final double interest =
      double.tryParse(values.text('interest').trim()) ?? 0;
  // 交叉校验在这里做：validator 只能看到单个字段，拿不到「还款金额」。
  // 抛出的信息会由 FormSheetContent 的 SnackBar 显示，弹层保持打开，
  // 所以写成完整可读的一句话，不写内部字段名。
  if (interest >= amount) {
    throw ArgumentError('利息需小于还款金额，本金要大于 0');
  }
  if (amount - interest > creditCard.balance + 0.000001) {
    throw ArgumentError('本金不能超过当前已用额度');
  }
  await credit.repay(
    creditCardId: creditCard.id!,
    fromAccountId: from,
    amount: amount,
    interest: interest,
    note: values.text('note'),
  );
}

/// 章程表单 → [CreditCardRule] → `CreditCardAccountController.saveRules`。
/// 所有字段都允许留空（用户嫌麻烦可以一项都不填），空串解析为 null / 0。
Future<void> _saveCardRules({
  required CreditCardAccountController credit,
  required int accountId,
  required CreditCardRule previous,
  required SheetFormValues values,
}) async {
  // 【为什么计息方式要兜底】SheetFormCustomItem 没被点过时，
  // FormSheetContent 不会把值写进 values（与 _TypeField 同一套行为）。
  // 用上一版章程兜底，避免「只改了日利率，却把计息方式清空」。
  // 文本项 / 开关项都带 initialValue，由公共组件初始化，无需兜底。
  final CreditInterestMethod method =
      values.raw('interestMethod') as CreditInterestMethod? ??
          previous.interestMethod;
  await credit.saveRules(
    accountId,
    CreditCardRule(
      accountId: accountId,
      bookingDay: int.tryParse(values.text('bookingDay').trim()),
      interestFreeDays:
          int.tryParse(values.text('interestFreeDays').trim()),
      minPaymentRule: values.text('minPaymentRule'),
      dailyRate: double.tryParse(values.text('dailyRate').trim()),
      interestMethod: method,
      monthlyCompound: values.flag('monthlyCompound'),
      gracePeriodDays:
          int.tryParse(values.text('gracePeriodDays').trim()) ?? 0,
      graceAmount: double.tryParse(values.text('graceAmount').trim()) ?? 0,
      cashAdvanceInterestFree: values.flag('cashAdvanceInterestFree'),
      installmentFeeRule: values.text('installmentFeeRule'),
      lateFeeRule: values.text('lateFeeRule'),
      note: values.text('rulesNote'),
      updatedAt: DateTime.now(),
    ),
  );
}

/// 章程里「可空」的数字项：留空合法，填了就必须是合法值。
/// 与开户表单的必填数字校验分开，不复用同一个 validator。
String? _optionalDayError(String raw, String label) {
  final String v = raw.trim();
  if (v.isEmpty) return null;
  final int? day = int.tryParse(v);
  if (day == null || day < 1 || day > 31) {
    return '请输入有效的$label（1 ~ 31）';
  }
  return null;
}

String? _optionalNonNegativeIntError(String raw, String label) {
  final String v = raw.trim();
  if (v.isEmpty) return null;
  final int? n = int.tryParse(v);
  if (n == null || n < 0) return '请输入有效的$label（不小于 0）';
  return null;
}

String? _optionalRateError(String raw) {
  final String v = raw.trim();
  if (v.isEmpty) return null;
  final double? n = double.tryParse(v);
  if (n == null || n < 0 || n >= 1) return '请输入 0 到 1 之间的小数';
  return null;
}

String? _optionalMoneyError(String raw) {
  final String v = raw.trim();
  if (v.isEmpty) return null;
  final double? n = double.tryParse(v);
  if (n == null || n < 0) return '请输入不小于 0 的金额';
  return null;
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
class _BindingPickerField extends StatefulWidget {
  const _BindingPickerField({
    required this.picks,
    required this.initial,
    required this.onChanged,
  });

  final List<CategoryPick<Object>> picks;
  final Set<Object> initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_BindingPickerField> createState() => _BindingPickerFieldState();
}

class _BindingPickerFieldState extends State<_BindingPickerField> {
  late Set<Object> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<Object>.of(widget.initial);
  }

  Future<void> _open() async {
    final Set<Object>? result = await CategoryPickerSheetContent.show<Object>(
      context,
      items: widget.picks,
      initialSelected: _selected,
      mode: CategoryPickMode.multiple,
      title: '选择支出分类',
      hint: '可多选；未选择表示不限制用途。',
    );
    if (result == null || !mounted) return;
    setState(() => _selected = Set<Object>.of(result));
    widget.onChanged(Set<Object>.of(result));
  }

  @override
  Widget build(BuildContext context) {
    final AppComponentColors component = AppColorSpec.component(context);
    final List<String> names = widget.picks
        .where((CategoryPick<Object> p) => _selected.contains(p.value))
        .map((CategoryPick<Object> p) => p.label)
        .toList(growable: false);
    final String summary = names.isEmpty
        ? '未选择表示不限制用途'
        : '${names.join('、')}（共 ${names.length} 个）';
    return GestureDetector(
      onTap: _open,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapSm,
          vertical: AppSpacingSpec.gapXs,
        ),
        decoration: BoxDecoration(
          color: component.badge,
          borderRadius: BorderRadius.circular(AppRadiusSpec.field),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.appText.caption
                    .copyWith(color: component.onChipIdle),
              ),
            ),
            const SizedBox(width: AppSpacingSpec.gapXxs),
            Icon(
              AppIcons.chevronRight,
              size: AppSheetSize.categoryIconSize,
              color: component.onChipIdle,
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeField extends StatefulWidget {
  const _TypeField({
    required this.kind,
    required this.initial,
    required this.onChanged,
  });

  final AccountKind kind;
  final AccountType initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_TypeField> createState() => _TypeFieldState();
}

class _TypeFieldState extends State<_TypeField> {
  late AccountType _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial.supports(widget.kind)
        ? widget.initial
        : AccountType.defaultTypeFor(widget.kind);
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: DropdownButton<AccountType>(
          value: _value,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: context.appText.body,
          items: <DropdownMenuItem<AccountType>>[
            for (final AccountType t in AccountType.allowedTypesFor(widget.kind))
              DropdownMenuItem<AccountType>(
                value: t,
                child: Text(t.label),
              ),
          ],
          onChanged: (AccountType? v) {
            if (v == null) return;
            setState(() => _value = v);
            widget.onChanged(v);
          },
        ),
      );
}

/// 转账表单里的「固定端」账户：只读展示当前账户，不提供下拉。
/// 初值由 [SheetFormCustomItem.initialValue] 写进表单值，提交时由
/// [_transfer] 再校验一次，保证「默认端 = 当前账户且不可修改」。
class _FixedAccountField extends StatelessWidget {
  const _FixedAccountField({required this.account});

  final AccountRecord account;

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapSm,
          vertical: AppSpacingSpec.gapXs,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${account.name} · ${MoneyFormat.yuan0(account.balance)}',
                style: context.appText.body,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacingSpec.gapXs),
            Text('', style: context.appText.caption),
          ],
        ),
      );
}

/// 账户下拉（转账 / 还款来源 / 关联还款卡共用）。
/// 【局部状态工作逻辑】内部持有选中 id，变化即上抛；没选时允许为 null，
/// 提交环节会给出「要先选好账户」的明确提示，不静默写库。
class _AccountPickerField extends StatefulWidget {
  const _AccountPickerField({
    required this.accounts,
    required this.hint,
    required this.onChanged,
    this.initialId,
  });

  final List<AccountRecord> accounts;
  final int? initialId;
  final String hint;
  final ValueChanged<Object?> onChanged;

  @override
  State<_AccountPickerField> createState() => _AccountPickerFieldState();
}

class _AccountPickerFieldState extends State<_AccountPickerField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initialId;
  }

  /// DropdownButton 要求 value 必须命中 items 之一，否则 assert 崩。
  /// 归档 / 删除过的关联还款卡可能已不在候选列表里，这里兜成未选。
  int? get _effectiveValue => widget.accounts.any(
        (AccountRecord r) => r.id == _value,
      )
      ? _value
      : null;

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: DropdownButton<int>(
          value: _effectiveValue,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: context.appText.body,
          hint: Text(widget.hint, style: context.appText.caption),
          items: <DropdownMenuItem<int>>[
            for (final AccountRecord r in widget.accounts)
              if (r.id != null)
                DropdownMenuItem<int>(
                  value: r.id,
                  child: Text(
                    '${r.name} · ${MoneyFormat.yuan0(r.balance)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          ],
          onChanged: (int? v) {
            setState(() => _value = v);
            widget.onChanged(v);
          },
        ),
      );
}

/// 章程里的「计息方式」下拉（3.4）。
/// 【局部状态工作逻辑】与 _TypeField 完全一致：本组件持有选中值，
/// 点选后 `onChanged` 上抛给 FormSheetContent 统一收集；没点过时
/// 不写值，由 _saveCardRules 用上一版章程兜底（见那里注释）。
class _InterestMethodField extends StatefulWidget {
  const _InterestMethodField({
    required this.initial,
    required this.onChanged,
  });

  final CreditInterestMethod initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_InterestMethodField> createState() => _InterestMethodFieldState();
}

class _InterestMethodFieldState extends State<_InterestMethodField> {
  late CreditInterestMethod _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: DropdownButton<CreditInterestMethod>(
          value: _value,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: context.appText.body,
          items: <DropdownMenuItem<CreditInterestMethod>>[
            for (final CreditInterestMethod m in CreditInterestMethod.values)
              DropdownMenuItem<CreditInterestMethod>(
                value: m,
                child: Text(m.label),
              ),
          ],
          onChanged: (CreditInterestMethod? v) {
            if (v == null) return;
            setState(() => _value = v);
            widget.onChanged(v);
          },
        ),
      );
}
