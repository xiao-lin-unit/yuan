import 'package:yuan/screens/ledger/asset_detail/a3_loan_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a4_stock_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a5_fund_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a6_other_invest_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/default_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a7_property_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a8_vehicle_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a9_valuable_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a10_business_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/a11_misc_sections.dart';

/// 资产详情页按类型分派的唯一真源。
/// 【所属模块】screens/ledger/asset_detail · 分派
/// 【实现功能】按 AzTypeSpec.code 返回对应 section；未登记的类型统一走兜底展示，骨架里不得再出现第二份 code 判断。
/// 【使用限制】const 无状态；只由骨架调用；新增类型必须在此登记，不得在页面内写 if/else。
/// 【入参与结果】收类型 code；返回 AzAssetDetailSections 实现。
/// 【异常与调用方处理】不抛异常；未知 code 返回 AzDefaultAssetSections。
class AzAssetDetailRegistry {
  const AzAssetDetailRegistry._();

  static AzAssetDetailSections of(String code) => switch (code) {
        'A3' => const AzLoanAssetSections(),
        'A4' => const AzStockAssetSections(),
        'A5' => const AzFundAssetSections(),
        'A6' => const AzA6AssetSections(),
        'A7' => const AzA7AssetSections(),
        'A8' => const AzA8AssetSections(),
        'A9' => const AzA9AssetSections(),
        'A10' => const AzA10AssetSections(),
        'A11' => const AzA11AssetSections(),
        _ => const AzDefaultAssetSections(),
      };
}
