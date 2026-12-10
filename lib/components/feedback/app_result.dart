import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/feedback/app_empty.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/feedback · 反馈族
/// 【实现功能】异常 / 成功 / 空结果统一结果页，覆盖 AppContentStatus.error / noNetwork / empty，AppPageState 统一调度。
/// 【使用限制】`status` 为 content 时直接返回 child；文案走 AppL10n，组件内禁止拼中文；`builder` 逃生口可完全接管渲染。
/// 【入参与结果】`AppResult({status, title, description, onRetry, retryLabel, builder})`；返回 Widget，调用方把它作为页面 body 使用。
/// 【异常与调用方处理】不抛异常；`onRetry` 为空时错误态只展示不提供重试，调用方需自行决定是否给恢复路径。
class AppResult extends StatelessWidget {
  const AppResult({
    super.key,
    required this.status,
    this.title,
    this.description,
    this.onRetry,
    this.retryLabel,
    this.builder,
  });
  final AppContentStatus status;
  final String? title;
  final String? description;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final Widget Function(BuildContext, AppContentStatus)? builder;

  @override
  Widget build(BuildContext context) {
    if (builder != null) return builder!(context, status);
    if (status == AppContentStatus.content) {
      return const SizedBox.shrink();
    }
    if (status == AppContentStatus.empty) {
      return AppEmpty(
        message: title,
        description: description,
        onAction: onRetry,
        actionLabel: retryLabel,
      );
    }
    final isNetwork = status == AppContentStatus.noNetwork;
    final scheme = AppColorSpec.global(context);
    return Semantics(
      liveRegion: true,
      label: title ?? (isNetwork ? AppL10n.noNetwork : AppL10n.error),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacingSpec.gapLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(isNetwork ? Icons.wifi_off : Icons.error_outline,
                  color: scheme.error, size: AppSpacingSpec.gapControl),
              const SizedBox(height: AppSpacingSpec.gapMd),
              Text(title ?? (isNetwork ? AppL10n.noNetwork : AppL10n.error),
                  style: Theme.of(context).textTheme.titleMedium),
              if (description != null) ...[
                const SizedBox(height: AppSpacingSpec.gapXs),
                Text(description!, style: Theme.of(context).textTheme.bodySmall),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: AppSpacingSpec.gapLg),
                FilledButton(
                    onPressed: onRetry,
                    child: Text(retryLabel ?? AppL10n.retry)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
