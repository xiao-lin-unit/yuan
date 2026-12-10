import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/accounts/widgets/account_sheets.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_shared.dart';

/// K2 信用卡账户：已用额度 Hero、还款账户信息、信用卡专属三格统计与四个动作。
/// 【所属模块】screens/accounts/account_detail · K2
/// 【实现功能】覆写 Hero / 信息项 / 统计 / 余额文案 / 功能格；信用卡只记消费与还款，不参与转账、不算息费。
/// 【使用限制】只由注册表在 kind=credit 时返回；不写库；逐笔余额按 creditLimitAfter − balanceAfter 还原时点可用额度。
/// 【入参与结果】各方法收 context / ctx 或 AccountEntryRecord；返回对应 Widget / 列表 / 文案。
/// 【异常与调用方处理】不抛异常；额度快照缺失显示「—」。
class K2CreditDetailSections extends AccountDetailSectionsBase {
  const K2CreditDetailSections();

  @override
  Widget buildHero(BuildContext context, AccountDetailContext ctx) {
    final AccountRecord a = ctx.account;
    final double limit = a.creditLimit ?? 0;
    return AppSummaryHero(
      label: '已用额度 / 总额度',
      trailing: accountKindBadge(context, a),
      value: '${MoneyFormat.yuan0(a.balance)} / '
          '${MoneyFormat.orDash(a.creditLimit)}',
      caption: '',
      detail: '可用 ${MoneyFormat.orDash(a.availableCredit)} · '
          '账单日每月 ${a.statementDay ?? "—"} 日 · '
          '还款日每月 ${a.dueDay ?? "—"} 日',
      progress: limit > 0 ? (a.balance / limit).clamp(0.0, 1.0) : 0,
      accent: context.tokens.warning,
      secondary: <AppInfoItem>[
        AppInfoItem(
          label: '可用额度',
          value: MoneyFormat.orDash(a.availableCredit),
        ),
        AppInfoItem(
          label: '最低还款（约）',
          value: MoneyFormat.yuan0(a.balance * a.minPaymentRate),
        ),
      ],
    );
  }

  @override
  List<AppInfoItem> buildInfoItems(
    BuildContext context,
    AccountDetailContext ctx,
  ) {
    final AccountRecord a = ctx.account;
    final AccountRecord? repayTo = a.repayAccountId == null
        ? null
        : ctx.catalog.byId(a.repayAccountId!);
    return <AppInfoItem>[
      AppInfoItem(label: '账户类型', value: '${a.kind.label} · ${a.type.label}'),
      AppInfoItem(label: '算进总账', value: a.includeInNetWorth ? '是' : '否'),
      AppInfoItem(label: '还款账户', value: repayTo?.name ?? '未设置'),
      AppInfoItem(label: '算进能花的钱', value: a.isLiquid ? '是' : '否'),
    ];
  }

  @override
  List<AppStatItem> buildStatItems(
    BuildContext context,
    AccountDetailContext ctx,
  ) {
    final double inbound = ctx.summary?.inbound ?? 0;
    final double outbound = ctx.summary?.outbound ?? 0;
    return <AppStatItem>[
      AppStatItem(label: '消费出账', value: MoneyFormat.yuan0(outbound)),
      AppStatItem(label: '还款入账', value: MoneyFormat.yuan0(inbound)),
      AppStatItem(label: '可用额度净减', value: MoneyFormat.yuan0(outbound - inbound)),
    ];
  }

  @override
  String get balanceLabel => '变动后可用额度';

  @override
  String buildBalanceValue(AccountEntryRecord entry) {
    final double? limitAfter = entry.creditLimitAfter;
    return MoneyFormat.orDash(
      limitAfter == null ? null : limitAfter - entry.balanceAfter,
    );
  }

  @override
  List<AppFloatingAction> extraActions(
    BuildContext context,
    AccountDetailContext ctx,
  ) =>
      <AppFloatingAction>[
        AppFloatingAction(
          label: '还款',
          icon: AppIcons.repay,
          emphasized: true,
          onPressed: () => unawaited(
            showAccountRepaySheet(
              context,
              catalog: ctx.catalog,
              credit: ctx.credit,
              creditCard: ctx.account,
            ),
          ),
        ),
        AppFloatingAction(
          label: '消费出账',
          icon: AppIcons.accountCreditCard,
          onPressed: () => unawaited(
            showAccountCreditSpendSheet(
              context,
              credit: ctx.credit,
              account: ctx.account,
            ),
          ),
        ),
        AppFloatingAction(
          label: '额度调整',
          icon: AppIcons.creditLimit,
          onPressed: () => unawaited(
            showAccountCreditLimitSheet(
              context,
              credit: ctx.credit,
              account: ctx.account,
            ),
          ),
        ),
        AppFloatingAction(
          label: '已用额度校准',
          icon: AppIcons.balanceAdjust,
          onPressed: () => unawaited(
            showAccountCreditAdjustSheet(
              context,
              credit: ctx.credit,
              account: ctx.account,
            ),
          ),
        ),
      ];
}
