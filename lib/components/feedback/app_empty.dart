import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/feedback · 反馈族
/// 【实现功能】无数据空态；统一图标、标题、说明、操作按钮与 48dp 触控区，消费 AppContentStatus.empty。
/// 【使用限制】只覆盖「无数据」，异常结果走 AppResult；文案必须取 AppL10n，组件内禁止拼中文；紧凑态用于选择器无结果。
/// 【入参与结果】`AppEmpty({message, description, icon, onAction, actionLabel, compact})`；message 为空时取 AppL10n.empty；description 为空时不渲染第二行；无返回值（Widget）。
/// 【异常与调用方处理】不抛异常；`onAction` 为空时不渲染按钮，调用方需自行保证空态可恢复（如提供刷新入口）。
class AppEmpty extends StatelessWidget {
  const AppEmpty({
    super.key,
    this.message,
    this.icon = Icons.inbox_outlined,
    this.onAction,
    this.actionLabel,
    this.compact = false,
    this.description,
  });
  final String? message;
  final String? description;
  final IconData icon;
  final VoidCallback? onAction;
  final String? actionLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = AppColorSpec.global(context);
    final gap = compact ? AppSpacingSpec.gapXs : AppSpacingSpec.gapMd;
    return Semantics(
      label: message ?? AppL10n.empty,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(compact ? AppSpacingSpec.gapSm : AppSpacingSpec.gapLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSize.lg * 2, color: scheme.onSurfaceVariant),
              SizedBox(height: gap),
              Text(message ?? AppL10n.empty,
                  style: Theme.of(context).textTheme.bodyMedium),
              if (description != null) ...[
                SizedBox(height: compact ? AppSpacingSpec.gapXxs : AppSpacingSpec.gapXs),
                Text(description!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
              if (onAction != null) ...[
                SizedBox(height: gap),
                FilledButton(
                    onPressed: onAction,
                    child: Text(actionLabel ?? AppL10n.retry)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
