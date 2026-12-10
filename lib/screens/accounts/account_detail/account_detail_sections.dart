import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_floating_actions.dart';
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_context.dart';

/// 账户详情页按类别分派的内容契约。
/// 【所属模块】screens/accounts/account_detail · 骨架契约
/// 【实现功能】声明 Hero / 账户信息 / 三格统计 / 逐笔余额文案 / 功能格五段；骨架只负责 AppDetailPage 外壳、留白、筛选与分页。
/// 【使用限制】纯展示 + 组装动作数据；不写库、不自建事务；不得 import 骨架文件；类别判断只允许出现在注册表与 AccountKindPolicies 中。
/// 【入参与结果】各方法收 BuildContext / AccountDetailContext；余额文案收 AccountEntryRecord。
/// 【异常与调用方处理】不抛异常；缺汇总数据时按 0 展示。
abstract class AccountDetailSections {
  const AccountDetailSections();

  Widget buildHero(BuildContext context, AccountDetailContext ctx);

  List<AppInfoItem> buildInfoItems(BuildContext context, AccountDetailContext ctx);

  List<AppStatItem> buildStatItems(BuildContext context, AccountDetailContext ctx);

  /// 逐笔流水副标题里的「变动后 X」标签。
  String get balanceLabel;

  /// 逐笔流水副标题里的余额数值文本。
  String buildBalanceValue(AccountEntryRecord entry);

  List<AppFloatingAction> buildActions(BuildContext context, AccountDetailContext ctx);
}
