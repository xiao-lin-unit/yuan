import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';
import 'package:yuan/components/feedback/app_result.dart';
import 'package:yuan/components/feedback/app_skeleton.dart';

/// 【所属模块】components/scaffold · 页面骨架族
/// 【实现功能】按 AppContentStatus 统一调度 loading / empty / error / noNetwork / content 五态，新页面不再手写 loading / empty / error。
/// 【使用限制】`child` 为 content 态的唯一内容；`loadingBuilder / emptyBuilder` 为逃生口；`status` 必须由上层状态机给出，组件不自行探测网络。
/// 【入参与结果】`AppPageState({required status, required child, onRetry, loadingLines})` 返回 Widget；调用方把它作为页面 body。
/// 【异常与调用方处理】不抛异常；`onRetry` 为空时错误态只展示，调用方需自行决定恢复路径。
class AppPageState extends StatelessWidget {
  const AppPageState({
    super.key,
    required this.status,
    required this.child,
    this.onRetry,
    this.loadingLines = 3,
    this.loadingBuilder,
    this.emptyBuilder,
  });
  final AppContentStatus status;
  final Widget child;
  final VoidCallback? onRetry;
  final int loadingLines;
  final Widget Function(BuildContext)? loadingBuilder;
  final Widget Function(BuildContext)? emptyBuilder;

  @override
  Widget build(BuildContext context) => switch (status) {
        AppContentStatus.content => child,
        AppContentStatus.loading =>
          loadingBuilder?.call(context) ?? AppSkeleton(lines: loadingLines),
        AppContentStatus.empty =>
          emptyBuilder?.call(context) ?? AppResult(
              status: AppContentStatus.empty, onRetry: onRetry),
        AppContentStatus.error => AppResult(
              status: AppContentStatus.error, onRetry: onRetry),
        AppContentStatus.noNetwork => AppResult(
              status: AppContentStatus.noNetwork, onRetry: onRetry),
      };
}
