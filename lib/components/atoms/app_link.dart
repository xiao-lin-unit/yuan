import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_control_base.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】文字链接，48dp 触控区、Semantics(button)、受控状态推导，统一走 AppControlBase。
/// 【使用限制】`onTap` 为 null 时自动降级为 disabled 且不响应点击；不得用 GestureDetector 裸包 Text 绕过触控区与语义。
/// 【入参与结果】`AppLink(text, {onTap, enabled, busy, semanticLabel})` 返回 Widget；点击回调无返回值。
/// 【异常与调用方处理】不抛异常；`onTap` 内部抛出的异常原样上抛，调用方需自行 try/catch 处理跳转失败等场景。
class AppLink extends StatelessWidget {
  const AppLink(
    this.text, {
    super.key,
    this.onTap,
    this.enabled = true,
    this.busy = false,
    this.semanticLabel,
  });
  final String text;
  final VoidCallback? onTap;
  final bool enabled;
  final bool busy;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final ctl = AppControlBase.derive(
        enabled: enabled && onTap != null, busy: busy);
    final scheme = AppColorSpec.global(context);
    return Semantics(
      button: true,
      enabled: ctl.interactable,
      label: semanticLabel ?? text,
      child: SizedBox(
        height: AppSpacingSpec.touchTarget,
        child: TextButton(
          onPressed: ctl.interactable ? onTap : null,
          style: TextButton.styleFrom(
            foregroundColor: ctl.interactable
                ? scheme.primary
                : scheme.onSurfaceVariant,
            minimumSize: const Size.fromHeight(AppSpacingSpec.touchTarget),
          ),
          child: Text(text),
        ),
      ),
    );
  }
}
