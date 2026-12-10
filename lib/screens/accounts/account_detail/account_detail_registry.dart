import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/screens/accounts/account_detail/account_detail_sections.dart';
import 'package:yuan/screens/accounts/account_detail/k1_liquid_sections.dart';
import 'package:yuan/screens/accounts/account_detail/k2_credit_sections.dart';
import 'package:yuan/screens/accounts/account_detail/k3_restricted_sections.dart';
import 'package:yuan/screens/accounts/account_detail/k4_investment_sections.dart';

/// 账户详情页按类别分派的唯一真源。
/// 【所属模块】screens/accounts/account_detail · 分派
/// 【实现功能】按 AccountKind 返回对应 section；与 AccountKindPolicies 分工：策略管转账校验与固定值，本表管页面内容装配。
/// 【使用限制】const 无状态；只由骨架调用；新增类别只在此登记，页面里不得出现第二份 kind 判断。
/// 【入参与结果】收 AccountKind；返回 AccountDetailSections 实现。
/// 【异常与调用方处理】穷尽 switch，新增类别漏补即编译期报错。
class AccountDetailRegistry {
  const AccountDetailRegistry._();

  static AccountDetailSections of(AccountKind kind) => switch (kind) {
        AccountKind.liquid => const K1LiquidDetailSections(),
        AccountKind.credit => const K2CreditDetailSections(),
        AccountKind.restricted => const K3RestrictedDetailSections(),
        AccountKind.investment => const K4InvestmentDetailSections(),
      };
}
