import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_elevation.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/contracts · 统一契约（浮层族）
/// 【实现功能】浮层族共用的 placement / zIndex / 遮罩 / 焦点陷阱 / 路由感知规格，并提供 6 个静态 preset。
/// 【使用限制】`zIndex` 必须来自 AppZIndex；浮层组件禁止自填层叠数字；`focusTrap` 在 Dialog / Drawer / HUD 必须为 true。
/// 【入参与结果】`AppOverlaySpec({required zIndex, ...})` 为不可变配置；`AppOverlaySpec.sheet / dialog / tooltip / dropdown / toast / hud` 为可直接使用的 preset，组件按 placement 与 barrierDismissible 渲染。
/// 【异常与调用方处理】不抛异常；`onDismiss` 由调用方自行实现并负责清理资源，契约不自动 dispose。
enum AppOverlayPlacement { top, bottom, start, end, center, aboveAnchor, belowAnchor }

@immutable
class AppOverlaySpec {
  const AppOverlaySpec({
    required this.zIndex,
    this.anchorKey,
    this.placement = AppOverlayPlacement.center,
    this.offset = AppSpacingSpec.gapXs,
    this.barrierDismissible = true,
    this.barrierOpacity = 0.32,
    this.focusTrap = false,
    this.routeAware = true,
    this.useSafeArea = true,
    this.onDismiss,
  });
  final double zIndex;
  final GlobalKey? anchorKey;
  final AppOverlayPlacement placement;
  final double offset;
  final bool barrierDismissible;
  final double barrierOpacity;
  final bool focusTrap;
  final bool routeAware;
  final bool useSafeArea;
  final VoidCallback? onDismiss;

  static const AppOverlaySpec tooltip = AppOverlaySpec(
      zIndex: AppZIndex.dropdown, placement: AppOverlayPlacement.aboveAnchor);
  static const AppOverlaySpec dropdown = AppOverlaySpec(
      zIndex: AppZIndex.dropdown, placement: AppOverlayPlacement.belowAnchor);
  static const AppOverlaySpec sheet = AppOverlaySpec(
      zIndex: AppZIndex.sheet, placement: AppOverlayPlacement.bottom,
      focusTrap: true);
  static const AppOverlaySpec dialog = AppOverlaySpec(
      zIndex: AppZIndex.dialog, placement: AppOverlayPlacement.center,
      focusTrap: true);
  static const AppOverlaySpec toast = AppOverlaySpec(
      zIndex: AppZIndex.toast, barrierDismissible: false);
  static const AppOverlaySpec hud = AppOverlaySpec(
      zIndex: AppZIndex.hud, barrierDismissible: false, focusTrap: true);
}
