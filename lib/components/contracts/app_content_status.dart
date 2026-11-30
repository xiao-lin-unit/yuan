import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/contracts · 统一契约（内容状态）
/// 【实现功能】加载 / 有内容 / 空 / 错误 / 无网络五态，供 AppPageState / AppResult / AppEmpty / AppSkeleton / AppRefreshList 与 AppCollection 共用。
/// 【使用限制】组件不得自定义第五套状态枚举；`AppPullStatus` 通过扩展映射到本枚举，不另写渲染分支。
/// 【入参与结果】枚举常量直接传给 `AppPageState(status:)`；扩展 `pullStatus` 返回对应 AppContentStatus。
/// 【异常与调用方处理】不抛异常；调用方需自行决定何时把业务异常映射为 error / noNetwork，契约不做网络探测。
enum AppContentStatus { loading, content, empty, error, noNetwork }
enum AppPullStatus { idle, pulling, canRelease, refreshing, complete }
enum AppFeedbackLevel { info, success, warning, error }

extension AppPullStatusX on AppPullStatus {
  AppContentStatus get contentStatus => switch (this) {
        AppPullStatus.idle => AppContentStatus.content,
        AppPullStatus.pulling => AppContentStatus.content,
        AppPullStatus.canRelease => AppContentStatus.content,
        AppPullStatus.refreshing => AppContentStatus.loading,
        AppPullStatus.complete => AppContentStatus.content,
      };
}
