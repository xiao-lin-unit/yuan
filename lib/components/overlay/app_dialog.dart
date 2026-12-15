import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_overlay.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/overlay · 浮层族
/// 【实现功能】Dialog 统一入口；`AppDialog.confirm()` 收口 ConfirmDialog / MessageBox，层叠取 AppOverlaySpec.dialog（AppZIndex.dialog）。
/// 【使用限制】业务页面禁止直接 showDialog，一律走本组件或 AppFeedback.confirm；`danger=true` 时确认按钮取 colorScheme.error / onError；barrierDismissible 取 spec。
/// 【入参与结果】`AppDialog.show<T>(context, {title, content, builder, dismissLabel})` 返回 `Future<T?>`，dismissLabel 可覆盖默认「关闭」文案；`confirm(context, title, {content, danger})` 返回 `Future<bool>`。
/// 【异常与调用方处理】context 不可用时 showDialog 抛异常并由调用方自行 try/catch；用户点遮罩关闭时 confirm 返回 false，调用方不要把它当异常。
class AppDialog {
  const AppDialog._();

  static Future<T?> show<T>(
    BuildContext context, {
    String? title,
    Widget? content,
    Widget Function(BuildContext)? builder,
    String? dismissLabel,
  }) {
    final spec = AppOverlaySpec.dialog;
    return showDialog<T>(
      context: context,
      barrierDismissible: spec.barrierDismissible,
      useSafeArea: spec.useSafeArea,
      builder: (ctx) => AlertDialog(
        title: title == null ? null : Text(title),
        content: builder?.call(ctx) ?? content,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceLarge)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(dismissLabel ?? AppL10n.close)),
        ],
      ),
    );
  }

  static Future<bool> confirm(
    BuildContext context,
    String title, {
    String? content,
    bool danger = false,
  }) async {
    final scheme = AppColorSpec.global(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: AppOverlaySpec.dialog.barrierDismissible,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: content == null ? null : Text(content),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppL10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError)
                : null,
            child: Text(AppL10n.confirm),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
}
