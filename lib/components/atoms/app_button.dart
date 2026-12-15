import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_control_base.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】统一按钮；variant 枚举 + builder 逃生口，不抄 50 个原生参数；异步期间锁 busy、展示 loading 并禁点。
/// 【使用限制】状态由 AppControlBase.derive 推导，禁止布尔三连；最小触控区 48dp；必须包 Semantics(label/enabled)；`onPressed` 为 null 自动 disabled。
/// 【入参与结果】`AppButton(label, {onPressed, variant, size, busy, enabled, errorText, icon, builder})`；onPressed 可为 `Future<void>` Function()，组件内部 await 后自行解锁。
/// 【异常与调用方处理】`onPressed` 内部异常原样上抛但 busy 锁一定在 finally 中解除，调用方需自行 try/catch 提示用户；不吞异常后继续后续流程。
class AppButton extends StatefulWidget {
  const AppButton(
    this.label, {
    super.key,
    this.onPressed,
    this.variant = AppControlVariant.primary,
    this.size = AppControlSize.standard,
    this.busy = false,
    this.enabled = true,
    this.errorText,
    this.icon,
    this.builder,
    this.semanticLabel,
  });
  final String label;
  final Future<void> Function()? onPressed;
  final AppControlVariant variant;
  final AppControlSize size;
  final bool busy;
  final bool enabled;
  final String? errorText;
  final IconData? icon;
  final Widget Function(BuildContext, AppControlBase)? builder;
  final String? semanticLabel;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _localBusy = false;

  Future<void> _handle() async {
    if (_localBusy) return;
    setState(() => _localBusy = true);
    try {
      await widget.onPressed?.call();
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctl = AppControlBase.derive(
      enabled: widget.enabled && widget.onPressed != null,
      busy: widget.busy || _localBusy,
      errorText: widget.errorText,
      size: widget.size,
      variant: widget.variant,
    );
    if (widget.builder != null) return widget.builder!(context, ctl);
    final scheme = AppColorSpec.global(context);
    final child = ctl.state == AppControlState.loading
        ? SizedBox(
            width: AppSpacingSpec.gapMd,
            height: AppSpacingSpec.gapMd,
            // 进度圈描边不是边框，走专用常量；收细边框时不影响它。
            child: const CircularProgressIndicator(
                strokeWidth: AppBorderSpec.progressStroke),
          )
        : Text(widget.label);
    final onPressed = ctl.interactable ? _handle : null;

    final Widget button = switch (ctl.variant) {
      AppControlVariant.primary => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
              minimumSize: Size.fromHeight(ctl.height)),
          child: child),
      AppControlVariant.secondary => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
              minimumSize: Size.fromHeight(ctl.height)),
          child: child),
      AppControlVariant.text => TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
              minimumSize: Size.fromHeight(ctl.height)),
          child: child),
      AppControlVariant.danger => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
              foregroundColor: scheme.onError,
              backgroundColor: scheme.error,
              minimumSize: Size.fromHeight(ctl.height)),
          child: child),
      AppControlVariant.ghost => IconButton(
          onPressed: onPressed,
          icon: Icon(widget.icon ?? Icons.circle_outlined),
          color: scheme.primary),
    };
    return Semantics(
      button: true,
      enabled: ctl.interactable,
      label: widget.semanticLabel ?? widget.label,
      child: SizedBox(height: ctl.height, child: button),
    );
  }
}
