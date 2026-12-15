import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';
import 'package:yuan/service/ledger/az_type_policy.dart';
import 'package:yuan/components/components.dart' as kit;
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/styles/app_fixed_colors.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/app_typography.dart';
part 'az_cards/az_type_icon.dart';
part 'az_cards/az_entry_card.dart';
part 'az_cards/az_info_items.dart';

// ── 组件私有尺寸（只服务本文件，全部引用全局令牌）───────────────
// const double _kIconSize = 36;
// const double _kIconGlyphSize = AppIconSize.medium;
// const double _kCardMinHeight = 76;
// const double _kBadgeRadius = AppRadiusSpec.small;
// const double _kGroupHeaderHeight = kMinTapTarget;

/// 资产 / 负债类型 → 语义图标。与账户页 `accountTypeIcon` 同一写法：
/// 映射放在业务模块内（不进全局图标表），因为只有资债列表 / 详情用得到。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】按 AzTypeSpec.code 返回已有矢量图标，不新增图标资产。
/// 【使用限制】只读函数；未知编码回退 AppIcons.other，调用方不得据此判断类型合法性。
/// 【入参与结果】收 AzTypeSpec；返回 IconData。
/// 【异常与调用方处理】不抛异常；调用方需先用 AzSchema.byCode 判空再取图标。
