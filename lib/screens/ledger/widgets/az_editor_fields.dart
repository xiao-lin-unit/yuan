
import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart'
    show
        AppIconBadge,
        AppSheetShell,
        SheetCloseButton,
        SheetHeader;

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/spec/app_spec.dart';
part 'az_editor_fields/az_account_asset_fields.dart';
part 'az_editor_fields/az_date_choice_fields.dart';
part 'az_editor_fields/az_icon_field.dart';

/// 资债图标候选：固定矢量图标，选中的是 key（字符串），不是让用户填图标名。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】登记可选图标及其显示名；azIconOf 把数据库里存的 key 还原成 IconData。
/// 【使用限制】只登记 components/icons 已存在的矢量图标；新增图标需同步加一项。
/// 【入参与结果】azIconChoices 为常量表；azIconOf(key) 返回 IconData，未知 key 回落 other。
/// 【异常与调用方处理】不抛异常；调用方不得把返回值写成新的图标资产路径。
const Map<String, IconData> azIconChoices = <String, IconData>{
  'finance': AppIcons.finance,
  'accounts': AppIcons.accounts,
  'property': AppIcons.property,
  'car': AppIcons.car,
  'gift': AppIcons.gift,
  'other': AppIcons.other,
  'housing': AppIcons.housing,
  'rent': AppIcons.rent,
  'schedule': AppIcons.schedule,
  'palette': AppIcons.palette,
  'category': AppIcons.category,
  'ledger': AppIcons.ledger,
};

