import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_overlay.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/overlay · 浮层族
/// 【实现功能】全局阻塞 Loading；层叠取 AppOverlaySpec.hud（AppZIndex.hud），并强制 AbsorbPointer 阻止下层交互。
/// 【使用限制】必须成对 show/hide，异常分支用 finally 关闭；业务页面优先用 `AppFeedback.of(context).loading()`，本组件是它的视觉实现。
/// 【入参与结果】`AppLoadingHUD.show(context)` 插入 OverlayEntry 并返回 AppLoadingHUDHandle；`handle.hide()` 移除；重复 show 返回同一个 handle。
/// 【异常与调用方处理】`Overlay.maybeOf(context, rootOverlay: true)` 返回 null 时 show 返回空 handle 且 hide 为 no-op，调用方无需 try/catch；`hide()` 重复调用安全。
class AppLoadingHUDHandle {
  AppLoadingHUDHandle._(this._entry);
  OverlayEntry? _entry;
  void hide() {
    _entry?.remove();
    _entry = null;
  }
}

class AppLoadingHUD {
  const AppLoadingHUD._();
  static AppLoadingHUDHandle? _current;

  static AppLoadingHUDHandle show(BuildContext context) {
    if (_current != null) return _current!;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return AppLoadingHUDHandle._(null);
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: Semantics(
          label: AppL10n.loading,
          child: AbsorbPointer(
            absorbing: true,
            child: Container(
              color: AppOverlaySpec.hud.barrierOpacity > 0
                  ? AppColorSpec.global(context).scrim.withAlpha(1)
                  : null,
              alignment: Alignment.center,
              child: const CircularProgressIndicator(),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    _current = AppLoadingHUDHandle._(entry);
    return _current!;
  }
}
