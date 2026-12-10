import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_sections.dart';
import 'package:yuan/screens/ledger/liability_detail/installment_sections.dart';
import 'package:yuan/screens/ledger/liability_detail/loan_sections.dart';

/// 负债详情页按类型分派的唯一真源。
/// 【所属模块】screens/ledger/liability_detail · 分派
/// 【实现功能】按 AzTypeSpec.code 返回对应 section；未知 code 兜底为贷款（与重构前 spec=null 时的行为一致）。
/// 【使用限制】const 无状态；只由骨架调用；新增类型只在此登记。
/// 【入参与结果】收类型 code；返回 AzLiabilityDetailSections 实现。
/// 【异常与调用方处理】不抛异常。
class AzLiabilityDetailRegistry {
  const AzLiabilityDetailRegistry._();

  static AzLiabilityDetailSections of(String code) => switch (code) {
        '分期' => const AzInstallmentLiabilitySections(),
        _ => const AzLoanLiabilitySections(),
      };
}
