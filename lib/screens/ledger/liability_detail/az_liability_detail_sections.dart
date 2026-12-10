import 'package:material_ui/material_ui.dart';

import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_context.dart';

/// 负债详情页类型专属内容的唯一契约。
/// 【所属模块】screens/ledger/liability_detail · 骨架契约
/// 【实现功能】声明还款计划表名与是否分期，并交出「当期应还」与「专属信息」两段内容；骨架按固定节奏插留白，section 内不得插区块级 SizedBox。
/// 【使用限制】纯展示；不读库、不写库；不得 import 骨架文件。
/// 【入参与结果】planTable 返回还款附表名；两个 build 方法收 context / AzLiabilityDetailContext，返回 Widget。
/// 【异常与调用方处理】不抛异常；无计划 / 无次表时由 section 自行降级展示。
abstract class AzLiabilityDetailSections {
  const AzLiabilityDetailSections();

  String get planTable;

  /// 是否是分期（用于还款 / 逾期检查接口的入参），由类型文件声明。
  bool get isInstallment;

  Widget buildDueBlock(BuildContext context, AzLiabilityDetailContext ctx);

  Widget buildSubInfoBlock(BuildContext context, AzLiabilityDetailContext ctx);
}
