import 'package:material_ui/material_ui.dart';

import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';
import 'package:yuan/screens/ledger/asset_detail/az_physical_trade_sections.dart';

/// 车辆（A8）详情页专属内容：交给共用装配函数，不重复写区块与筛选。
/// 【所属模块】screens/ledger/asset_detail · A8
/// 【实现功能】只声明该类型允许的交易动作与次表初始金额列；专属信息、记录概览、历史记录由 azPhysicalSections 装配。
/// 【使用限制】只在 A8 时由注册表返回；纯展示，不写库，不反向 import 骨架。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 `List<Widget>`。
/// 【异常与调用方处理】不抛异常。
class AzA8AssetSections extends AzAssetDetailSections {
  const AzA8AssetSections();

  @override
/// 【所属模块】screens/ledger/asset_detail · A8
/// 【实现功能】按契约装配 A8 详情页区块：专属信息、买入 / 卖出 / 出租三类动作格、记录概览与历史记录。
/// 【使用限制】覆写实现，不得改为在骨架内按类型分支；纯展示，不写库，不反向 import 骨架。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 `List<Widget>`。
/// 【异常与调用方处理】不抛异常；缺次表时由共用装配函数返回空列表。
  @override
/// 【所属模块】screens/ledger/asset_detail · A8
/// 【实现功能】按契约装配 A8 详情页区块：专属信息、买入 / 卖出 / 出租三类动作格、记录概览与历史记录。
/// 【使用限制】覆写实现，不得改为在骨架内按类型分支；纯展示，不写库，不反向 import 骨架。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 `List<Widget>`。
/// 【异常与调用方处理】不抛异常；缺次表时由共用装配函数返回空列表。
  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) =>
      azPhysicalSections(
        context,
        ctx,
        kinds: const <AzTradeKind>[AzTradeKind.buy, AzTradeKind.sell, AzTradeKind.rent],
        initialAmountColumn: 'purchase_amount',
      );
}
