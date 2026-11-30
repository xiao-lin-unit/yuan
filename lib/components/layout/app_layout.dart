import 'package:material_ui/material_ui.dart';

import '../tokens/app_metrics.dart';

/// 【所属模块】components/layout · 布局族
/// 【实现功能】响应式断点的唯一判定处：窗口宽度 → compact / medium / expanded，导航与内容读同一个数，避免「导航判 expanded、内容判 medium」的错位。
/// 【使用限制】宽度必须来自 `MediaQuery.sizeOf(context).width`（整个 view 的宽），不要用 LayoutBuilder 的约束宽；本项目 AppShell 已有等价实现，业务页面二选一使用，不要同时 import 两套同名类。
/// 【入参与结果】`windowSizeOf(double)` 返回 AppWindowSize；`useNavigationRail(AppWindowSize)` 返回 bool（medium / expanded 为 true）；无其他状态。
/// 【异常与调用方处理】不抛异常；宽度非有限值按 compact 处理，调用方需自行保证不在极小窗口下渲染 expanded 专属布局。
enum AppWindowSize { compact, medium, expanded }

class AppLayout {
  const AppLayout._();

  static AppWindowSize windowSizeOf(double width) {
    if (!width.isFinite || width < AppBreakpoint.medium) {
      return AppWindowSize.compact;
    }
    if (width < AppBreakpoint.expanded) return AppWindowSize.medium;
    return AppWindowSize.expanded;
  }

  static bool useNavigationRail(AppWindowSize size) =>
      size != AppWindowSize.compact;
}
