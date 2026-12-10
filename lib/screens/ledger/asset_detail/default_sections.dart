import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';

const String _kNoSub = '尚未录入次表。';
const String _kSubSection = '专属信息';

/// 未登记类型的兜底区块：次表列按策略逐项展示，不摆任何类型专属动作。
/// 【所属模块】screens/ledger/asset_detail · 兜底
/// 【实现功能】按 AzAssetDetailSections 契约交出一段「类型 · 专属信息」；无次表时给空态文案。
/// 【使用限制】只在注册表未命中 A3/A4/A5 时返回；纯展示，不写库。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 List<Widget>（恒 1 项）。
/// 【异常与调用方处理】不抛异常。
class AzDefaultAssetSections extends AzAssetDetailSections {
  const AzDefaultAssetSections();

  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    return <Widget>[
      AppFunctionSection(
        title: '${ctx.spec.label} · $_kSubSection',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: sub == null
              ? Text(_kNoSub, style: context.appText.caption)
              : AppInfoGrid(
                  items: ctx.policy == null
                      ? azInfoItems(sub)
                      : azPolicyInfoItems(sub, ctx.policy!),
                ),
        ),
      ),
    ];
  }
}
