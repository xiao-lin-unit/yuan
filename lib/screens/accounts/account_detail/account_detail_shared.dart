import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/account_kind_policy.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/account/savings_account_controller.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/accounts/widgets/account_sheets.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_shared.dart';

/// 逐笔流水的图标：按流水类型取，不按账户类别分。
/// 【所属模块】screens/accounts/account_detail · 共享
/// 【实现功能】AccountEntryType → IconData 的单一映射，供骨架分组列表使用。
/// 【使用限制】纯函数；不读库。
/// 【入参与结果】收 AccountEntryType；返回 IconData。
/// 【异常与调用方处理】不抛异常；穷尽 switch。
IconData accountEntryIcon(AccountEntryType type) => switch (type) {
      AccountEntryType.opening => AppIcons.accountAdd,
      AccountEntryType.expense => AppIcons.category,
      AccountEntryType.income => AppIcons.salary,
      AccountEntryType.transferOut || AccountEntryType.transferIn =>
        AppIcons.transfer,
      AccountEntryType.adjustment => AppIcons.balanceAdjust,
      AccountEntryType.creditSpend => AppIcons.accountCreditCard,
      AccountEntryType.creditRepay => AppIcons.repay,
      AccountEntryType.assetBuy => AppIcons.repay,
      AccountEntryType.assetSell => AppIcons.accountCreditCard,
      AccountEntryType.interest => AppIcons.balanceAdjust,
    };

/// 分类标记：用当前主题色的容器色做底，承担「这是哪一类账户」的状态职能。
/// 【所属模块】screens/accounts/account_detail · 共享
/// 【实现功能】生成 Hero 右上角的类型徽章，颜色取 AppColorSpec 组件色组。
/// 【使用限制】只读；不写库。
/// 【入参与结果】收 context / AccountRecord；返回 Widget。
/// 【异常与调用方处理】不抛异常。
Widget accountKindBadge(BuildContext context, AccountRecord account) {
  final AppComponentColors colors = AppColorSpec.component(context);
  return Container(
    padding: AppSpacingSpec.badge,
    decoration: BoxDecoration(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadiusSpec.card),
    ),
    child: Text(
      account.kind.label,
      style: context.appText.caption.copyWith(
        color: colors.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// 转入 / 转出：标签与允许对手类别全部来自 AccountKindPolicy，页面不写类别分叉。
/// 【所属模块】screens/accounts/account_detail · 共享
/// 【实现功能】按策略生成两个转账入口；supportsTransfer=false 时返回空列表。
/// 【使用限制】只由 AccountDetailSectionsBase.buildActions 调用；不得在别处重复生成。
/// 【入参与结果】收 BuildContext / AccountDetailContext；返回 List<AppFloatingAction>。
/// 【异常与调用方处理】不抛异常。
List<AppFloatingAction> accountTransferActions(
  BuildContext context,
  AccountDetailContext ctx,
) {
  final AccountKindPolicy policy = AccountKindPolicies.of(ctx.account.kind);
  if (!policy.supportsTransfer) return const <AppFloatingAction>[];
  return <AppFloatingAction>[
    AppFloatingAction(
      label: policy.transferInLabel,
      icon: AppIcons.transfer,
      onPressed: () => unawaited(
        showAccountTransferSheet(
          context,
          catalog: ctx.catalog,
          savings: ctx.savings,
          account: ctx.account,
          direction: AccountTransferDirection.inwards,
        ),
      ),
    ),
    AppFloatingAction(
      label: policy.transferOutLabel,
      icon: AppIcons.transfer,
      onPressed: () => unawaited(
        showAccountTransferSheet(
          context,
          catalog: ctx.catalog,
          savings: ctx.savings,
          account: ctx.account,
          direction: AccountTransferDirection.outwards,
        ),
      ),
    ),
  ];
}

/// 归档 / 恢复：四类账户通用，已归档账户显示「恢复账户」。
/// 【所属模块】screens/accounts/account_detail · 共享
/// 【实现功能】生成唯一的生命周期入口，保证 3.7 / 10.7 可逆。
/// 【使用限制】只由 AccountDetailSectionsBase.buildActions 追加一次。
/// 【入参与结果】收 BuildContext / AccountDetailContext；返回 AppFloatingAction。
/// 【异常与调用方处理】不抛异常。
AppFloatingAction accountArchiveAction(
  BuildContext context,
  AccountDetailContext ctx,
) {
  final AccountRecord a = ctx.account;
  return AppFloatingAction(
    label: a.archived ? '恢复账户' : '归档账户',
    icon: a.archived ? AppIcons.unarchive : AppIcons.archive,
    onPressed: () => unawaited(
      showAccountArchiveSheet(
        context,
        catalog: ctx.catalog,
        account: a,
        archive: !a.archived,
      ),
    ),
  );
}

/// 四类账户共用的默认实现：非信用卡、非受限资金的展示与动作口径。
/// 【所属模块】screens/accounts/account_detail · 共享
/// 【实现功能】提供 Hero / 信息项 / 三格统计 / 余额文案 / 功能格的默认实现；类型文件只覆写自己不同的部分与 extraActions。
/// 【使用限制】纯展示 + 动作数据；不写库；类别分派由注册表完成，本类不得写 kind 判断。
/// 【入参与结果】构造无参；extraActions 由子类实现。
/// 【异常与调用方处理】不抛异常；summary 为 null 时统计按 0。
abstract class AccountDetailSectionsBase extends AccountDetailSections {
  const AccountDetailSectionsBase();

  /// 类型专属的额外功能格（不含转入/转出与归档，那两项由基类统一给）。
  List<AppFloatingAction> extraActions(
    BuildContext context,
    AccountDetailContext ctx,
  );

  @override
  Widget buildHero(BuildContext context, AccountDetailContext ctx) {
    final AccountRecord a = ctx.account;
    return AppSummaryHero(
      label: '当前余额',
      trailing: accountKindBadge(context, a),
      value: MoneyFormat.yuan(a.balance),
      caption: '',
      secondary: <AppInfoItem>[
        AppInfoItem(label: '初始余额', value: MoneyFormat.yuan0(a.initialBalance)),
        const AppInfoItem(label: '绑定用途', value: '不限'),
      ],
    );
  }

  @override
  List<AppInfoItem> buildInfoItems(
    BuildContext context,
    AccountDetailContext ctx,
  ) {
    final AccountRecord a = ctx.account;
    return <AppInfoItem>[
      AppInfoItem(
        label: '账户类型',
        value: '${a.kind.label} · ${a.type.label}',
      ),
      AppInfoItem(label: '算进总账', value: a.includeInNetWorth ? '是' : '否'),
      AppInfoItem(
        label: '备注',
        value: a.note.isEmpty ? '未填写' : a.note,
      ),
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
      AppStatItem(label: '总入账', value: MoneyFormat.yuan0(inbound)),
      AppStatItem(label: '总出账', value: MoneyFormat.yuan0(outbound)),
      AppStatItem(label: '净变动', value: MoneyFormat.yuan0(inbound - outbound)),
    ];
  }

  @override
  String get balanceLabel => '变动后余额';

  @override
  String buildBalanceValue(AccountEntryRecord entry) =>
      MoneyFormat.yuan0(entry.balanceAfter);

  @override
  List<AppFloatingAction> buildActions(
    BuildContext context,
    AccountDetailContext ctx,
  ) =>
      <AppFloatingAction>[
        ...accountTransferActions(context, ctx),
        ...extraActions(context, ctx),
        accountArchiveAction(context, ctx),
      ];
}
