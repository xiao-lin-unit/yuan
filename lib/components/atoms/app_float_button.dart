import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_disclosure.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/atoms · 基础族
/// 【实现功能】悬浮按钮；单按钮与 Group 合并为同一组件的 actions 配置数组，展开状态走 AppDisclosure 受控契约。
/// 【使用限制】`actions` 为空时只显示主按钮；展开态不持有在组件内部，必须由调用方把 disclosure 写回；每个动作 48dp 触控区 + Semantics。
/// 【入参与结果】`AppFloatButton({icon, onPressed, actions, disclosure})`；`AppFloatAction(label, icon, onPressed)` 为配置数组元素；返回 Widget。
/// 【异常与调用方处理】不抛异常；`disclosure.onChanged` 为 null 时组件只读，调用方需自行保证展开能收起。
@immutable
class AppFloatAction {
  const AppFloatAction({required this.label, required this.icon, required this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

class AppFloatButton extends StatelessWidget {
  const AppFloatButton({
    super.key,
    this.icon = Icons.add,
    this.onPressed,
    this.actions = const [],
    this.disclosure,
    this.label,
  });
  final IconData icon;
  final VoidCallback? onPressed;
  final String? label;
  final List<AppFloatAction> actions;
  final AppDisclosure? disclosure;

  @override
  Widget build(BuildContext context) {
    final scheme = AppColorSpec.global(context);
    final expanded = disclosure?.isActive('float') ?? false;
    return Semantics(
      container: true,
      label: AppL10n.fab,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (expanded)
            for (final a in actions)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
                child: Semantics(
                  button: true,
                  label: a.label,
                  child: FloatingActionButton.small(
                    heroTag: a.label,
                    backgroundColor: scheme.secondaryContainer,
                    foregroundColor: scheme.onSecondaryContainer,
                    onPressed: a.onPressed,
                    tooltip: a.label,
                    child: Icon(a.icon, size: AppIconSize.sm),
                  ),
                ),
              ),
          if (actions.isEmpty)
            FloatingActionButton(
              heroTag: 'app_float_main',
              onPressed: onPressed,
              tooltip: label,
              child: Icon(icon, size: AppIconSize.lg),
            )
          else
            FloatingActionButton(
              heroTag: 'app_float_main',
              tooltip: label,
              onPressed: disclosure == null
                  ? null
                  : () {
                      final next = disclosure!.toggle('float');
                      next.onChanged(next.activeKeys);
                    },
              child: Icon(expanded ? Icons.close : icon, size: AppIconSize.lg),
            ),
        ],
      ),
    );
  }
}
