import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

/// 资产详情页骨架传给类型专属 section 的只读入参。
/// 【所属模块】screens/ledger/asset_detail · 骨架契约
/// 【实现功能】把共享账本、主次表行、类型元数据与两个行情更新回调一次性交给 section，section 不自行读 Provider、不写库。
/// 【使用限制】不可变；section 不得反向 import 骨架；onUpdatePrice / onUpdateNav 由骨架无条件构造，只有对应类型会调用。
/// 【入参与结果】构造收 data / row / spec / sub / policy / 两个回调；assetId 由 row.id 派生。
/// 【异常与调用方处理】不抛异常；sub 可为 null，section 自行判空。
class AzAssetDetailContext {
  const AzAssetDetailContext({
    required this.data,
    required this.row,
    required this.spec,
    required this.sub,
    required this.policy,
    required this.onUpdatePrice,
    required this.onUpdateNav,
  });

  final AzData data;
  final AzRecord row;
  final AzTypeSpec spec;
  final AzRecord? sub;
  final AzTypePolicy? policy;
  final VoidCallback onUpdatePrice;
  final VoidCallback onUpdateNav;

  int get assetId => row.id;
}
