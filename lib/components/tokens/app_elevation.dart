import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_palette.dart';
import 'package:yuan/components/tokens/app_spacing.dart';

/// 【所属模块】components/tokens · 设计令牌（层叠与阴影）
/// 【实现功能】浮层族共用的一张层叠表 + 由 colorScheme 计算的阴影，杜绝 SnackBar 压住 Dialog。
/// 【使用限制】浮层组件必须引用 `AppOverlaySpec` 的静态 preset 取这里的 zIndex，禁止自填数字；阴影不写 rgba 字面量。
/// 【入参与结果】`AppElevation.of(ColorScheme, {level})` 返回 `List<BoxShadow>`；`AppZIndex.*` 为 double 常量，单调 0→70。
/// 【异常与调用方处理】不抛异常；调用方需自行保证 zIndex 单调递增，新增浮层先在本表登记再建组件。
class AppZIndex {
  const AppZIndex._();
  static const double content = 0;
  static const double sticky = 10;
  static const double dropdown = 20;
  static const double sheet = 30;
  static const double dialog = 40;
  static const double toast = 50;
  static const double hud = 60;
  static const double beam = 70;
}

class AppElevation {
  const AppElevation._();
  static List<BoxShadow> of(ColorScheme s, {int level = 1}) => [
    BoxShadow(
      color: AppPalette.overlay(s.shadow, s.surface, .08),
      blurRadius: AppSpacing.s1 + 2,
      offset: const Offset(0, 3),
    ),
    if (level >= 2)
      BoxShadow(
        color: AppPalette.overlay(s.shadow, s.surface, .12),
        blurRadius: AppSpacing.s4,
        offset: const Offset(0, 6),
      ),
  ];
}
