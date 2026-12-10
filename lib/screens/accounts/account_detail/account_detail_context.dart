import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/account/credit_card_account_controller.dart';
import 'package:yuan/service/account/savings_account_controller.dart';

/// 账户详情页骨架传给类型专属 section 的只读入参。
/// 【所属模块】screens/accounts/account_detail · 骨架契约
/// 【实现功能】把共享账本、两个业务处理器、账户行与流水汇总一次性交给 section。
/// 【使用限制】不可变；section 不得反向 import 骨架、不得持有分页 / 方向筛选状态。
/// 【入参与结果】构造收 catalog / savings / credit / account / summary；消费方只读。
/// 【异常与调用方处理】不抛异常；summary 在加载态可能为 null。
class AccountDetailContext {
  const AccountDetailContext({
    required this.catalog,
    required this.savings,
    required this.credit,
    required this.account,
    required this.summary,
  });

  final AccountController catalog;
  final SavingsAccountController savings;
  final CreditCardAccountController credit;
  final AccountRecord account;
  final AccountEntrySummary? summary;
}
