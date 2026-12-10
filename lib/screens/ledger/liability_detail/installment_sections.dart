import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_shared.dart';

/// 分期（subTable = az_liability_installment）的详情页区块。
/// 【所属模块】screens/ledger/liability_detail · 分期
/// 【实现功能】只声明还款计划表名，两段区块复用共享基类；不在页面里另写一套分期判断。
/// 【使用限制】只由 AzLiabilityDetailRegistry 在 code='分期' 时返回。
/// 【入参与结果】无入参；planTable 返回 az_liability_installment_repay。
/// 【异常与调用方处理】不抛异常。
class AzInstallmentLiabilitySections extends AzLiabilitySectionsBase {
  const AzInstallmentLiabilitySections();

  @override
  String get planTable => 'az_liability_installment_repay';

  @override
  bool get isInstallment => true;
}
