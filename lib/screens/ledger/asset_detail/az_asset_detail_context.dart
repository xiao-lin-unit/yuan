import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';

/// 资产详情页骨架传给类型专属 section 的只读入参。
/// 【所属模块】screens/ledger/asset_detail · 骨架契约
/// 【实现功能】把共享账本、主次表行、类型元数据与动作回调一次性交给 section，section 不自行读 Provider、不写库。
/// 【使用限制】不可变；section 不得反向 import 骨架；行情与收益确认回调由骨架构造，只有对应类型会调用。
/// 【入参与结果】构造收 data / row / spec / sub / policy / 两个行情回调 / 可选收益确认回调；assetId 由 row.id 派生。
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
    this.onConfirmIncome,
  });

  final AzData data;
  final AzRecord row;
  final AzTypeSpec spec;
  final AzRecord? sub;
  final AzTypePolicy? policy;
  final VoidCallback onUpdatePrice;
  final VoidCallback onUpdateNav;

  /// A6 收益记录「确认到账」：动作留在骨架，section 只传记录 id，不自行读服务。
  /// 【所属模块】screens/ledger/asset_detail · 骨架契约
  /// 【实现功能】把一次收益确认动作注入专属 section，保持 section 纯展示、零写库。
  /// 【使用限制】可选；只有 A6 section 会调用，其余类型传 null 或不传。
  /// 【入参与结果】收记录 id；返回 `Future<void>`，调用方必须 await 并自行判 mounted。
  /// 【异常与调用方处理】异常由骨架捕获并提示；section 不处理。
  final Future<void> Function(int recordId)? onConfirmIncome;

  int get assetId => row.id;
}
