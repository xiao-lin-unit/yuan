import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/screens/accounts/widgets/account_sheets.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_shared.dart';

/// K4 投资账户：默认展示口径 + 可用金额调整。
/// 【所属模块】screens/accounts/account_detail · K4
/// 【实现功能】只覆写 extraActions 给出「可用调整」；契-15 要求该动作同事务同步增减净转入额，由 Savings 侧保证。
/// 【使用限制】只由注册表在 kind=investment 时返回；不写库。
/// 【入参与结果】无入参；extraActions 收 context / ctx，返回单元素列表。
/// 【异常与调用方处理】不抛异常。
class K4InvestmentDetailSections extends AccountDetailSectionsBase {
  const K4InvestmentDetailSections();

  @override
  List<AppFloatingAction> extraActions(
    BuildContext context,
    AccountDetailContext ctx,
  ) =>
      <AppFloatingAction>[
        AppFloatingAction(
          label: '可用调整',
          icon: AppIcons.balanceAdjust,
          onPressed: () => unawaited(
            showAccountAdjustSheet(
              context,
              savings: ctx.savings,
              account: ctx.account,
            ),
          ),
        ),
      ];
}
