import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

/// 负债详情页骨架传给类型专属 section 的只读入参。
/// 【所属模块】screens/ledger/liability_detail · 骨架契约
/// 【实现功能】把共享账本、主次表行、类型元数据与「当期应还」现算结果一次性交给 section。
/// 【使用限制】不可变；section 不得反向 import 骨架、不得自行查还款计划表。
/// 【入参与结果】构造收 data / row / spec / sub / policy / plan / dueTotal；liabilityId 由 row.id 派生。
/// 【异常与调用方处理】不抛异常；spec / sub / plan 均可能为 null。
class AzLiabilityDetailContext {
  const AzLiabilityDetailContext({
    required this.data,
    required this.row,
    required this.spec,
    required this.sub,
    required this.policy,
    required this.plan,
    required this.dueTotal,
  });

  final AzData data;
  final AzRecord row;
  final AzTypeSpec? spec;
  final AzRecord? sub;
  final AzTypePolicy? policy;
  final AzRecord? plan;
  final double dueTotal;

  int get liabilityId => row.id;
}
