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
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/accounts/widgets/account_sheets.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_shared.dart';

/// K3 其他资金账户：受限余额 Hero、绑定用途与余额调整。
/// 【所属模块】screens/accounts/account_detail · K3
/// 【实现功能】覆写 Hero（label 写清受限、绑定用途提到次要指标第一格）与 extraActions（社保不显示绑定用途）。
/// 【使用限制】只由注册表在 kind=restricted 时返回；不写库；社保锁定口径与表单 / Controller 三道锁一致。
/// 【入参与结果】各方法收 context / ctx；返回对应 Widget / 列表。
/// 【异常与调用方处理】不抛异常。
class K3RestrictedDetailSections extends AccountDetailSectionsBase {
  const K3RestrictedDetailSections();

  @override
  Widget buildHero(BuildContext context, AccountDetailContext ctx) {
    final AccountRecord a = ctx.account;
    return AppSummaryHero(
      label: '受限资金余额',
      trailing: accountKindBadge(context, a),
      value: MoneyFormat.yuan(a.balance),
      caption: '',
      secondary: <AppInfoItem>[
        AppInfoItem(
          label: '绑定用途',
          value: '${ctx.catalog.bindingsOf(a.id!).length} 类',
        ),
        AppInfoItem(label: '初始余额', value: MoneyFormat.yuan0(a.initialBalance)),
      ],
    );
  }

  @override
  List<AppFloatingAction> extraActions(
    BuildContext context,
    AccountDetailContext ctx,
  ) {
    final AccountRecord a = ctx.account;
    return <AppFloatingAction>[
      // 3.5 社保账户默认不绑定任何支出类型且不可编辑绑定；只锁社保，公积金可绑定。
      if (a.type != AccountType.socialSecurity)
        AppFloatingAction(
          label: '绑定用途',
          icon: AppIcons.binding,
          onPressed: () => unawaited(
            showAccountBindingsSheet(
              context,
              catalog: ctx.catalog,
              savings: ctx.savings,
              account: a,
            ),
          ),
        ),
      AppFloatingAction(
        label: '余额调整',
        icon: AppIcons.balanceAdjust,
        onPressed: () => unawaited(
          showAccountAdjustSheet(
            context,
            savings: ctx.savings,
            account: a,
          ),
        ),
      ),
    ];
  }
}
