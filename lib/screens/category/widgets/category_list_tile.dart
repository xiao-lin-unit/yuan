import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/styles/app_decorations.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/icon/app_icon_badge.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/components/image/app_image.dart';
import 'package:yuan/styles/spec/app_spec.dart';
part 'category_list_tile/category_list_tile_card.dart';
part 'category_list_tile/category_list_tile_parts.dart';

// ── 组件私有样式（只服务本文件）────────────────────────────────
const double _kTileIconSize = 36;
const double _kTileIconGlyph = 20;
const double _kMiniActionHeight = 30;
const double _kMiniActionMinWidth = 34;
const double _kCardGap = AppSpacingSpec.gapTileIcon;
const double _kHiddenOpacity = 0.5;

/// 分类管理页的一行。业务私有组件：只服务本页面，样式仍全部引用全局令牌，
/// 颜色只从 ColorScheme / AppThemeTokens 取，不写死任何 hex。
///
/// 结构：拖拽手柄 → 圆形图标（可点开编辑器）→ 【名称独占一行】+
/// 【排序 + 徽章 Wrap】→ 操作区（序号 / 在用 / 编辑 / 删除）。
///
/// 【布局说明】名称原来和「预设 / 已隐藏 / 语义」几个固定宽度徽章挤在
/// 同一个 Row 里：隐藏项多一个「已隐藏」徽章就会把整行撑出约 43dp，
/// Flutter 在右侧画出 "RIGHT OVERFLOWED BY ... PIXELS" 竖排溢出提示，
/// 名称也常被 ellipsis 挤没。现在拆成两行：
///   ① 名称单独一行，只受 Expanded 的宽度约束，必然显示得出来；
///   ② 排序数字与所有徽章放进 [Wrap]，徽章多时自动折行，横向永不溢出。
/// 修改时间按需求不再在这行展示，元信息只留「排序 N」。
