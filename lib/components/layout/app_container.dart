import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/layout · 布局族
/// 【实现功能】页面级限宽容器，统一左右边距；宽屏时按 AppBreakpoint 决定是否居中收窄，导航与内容读同一个宽度。
/// 【使用限制】`maxWidth` 为 null 时不限宽；padding 只允许用 AppSpacingSpec.pageInset；禁止在页面里再套一层 SafeArea（由 AppScaffold 统一内建）。
/// 【入参与结果】`AppContainer({child, maxWidth, padding})` 返回 Widget；调用方把它作为页面 body 的最外层。
/// 【异常与调用方处理】不抛异常；`maxWidth` 小于 padding*2 时由 Flutter 布局约束自行处理，调用方需自行保证合理取值。
class AppContainer extends StatelessWidget {
  const AppContainer({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding = AppSpacingSpec.pageInset,
  });
  final Widget child;
  final double? maxWidth;
  final double padding;

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: child,
    );
    if (maxWidth != null) {
      content = Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth!),
          child: content,
        ),
      );
    }
    return content;
  }
}
