import 'package:material_ui/material_ui.dart';

import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';

/// 资产详情页类型专属内容的唯一契约：骨架负责外壳与留白，类型文件只交区块序列。
/// 【所属模块】screens/ledger/asset_detail · 骨架契约
/// 【实现功能】build 返回按展示顺序排列的专属区块；骨架在每个区块前插 gapXl、整段末尾补 gapMd，section 内不得再插区块级留白。
/// 【使用限制】纯展示；不读库、不写库、不自建事务；不得 import 骨架文件；新增类型只加一份实现 + 注册表一行。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 `List<Widget>`（可为空）。
/// 【异常与调用方处理】不抛异常；缺次表时由 section 自行决定降级展示。
abstract class AzAssetDetailSections {
  const AzAssetDetailSections();

  List<Widget> build(BuildContext context, AzAssetDetailContext ctx);
}
