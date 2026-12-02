import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/scaffold · 页面骨架族
/// 【实现功能】页面骨架；内建 SafeArea、AppBar、bottomNav、键盘避让、点击空白收键盘，合并 PageHeader / NavBar / SafeArea / BackTop。
/// 【使用限制】`resizeToAvoidBottomInset: true` 不能改（项目 AppShell 的键盘避让根开关同理）；`bottomNav` 与 AppShell 的全局导航二选一，不要同时渲染两层；`builder` 逃生口可接管 body。
/// 【入参与结果】`AppScaffold({title, body, actions, bottomNav, floatingActionButton, builder})` 返回 Widget；`title` 为空时不渲染 AppBar。
/// 【异常与调用方处理】不抛异常；`body` 内部构建异常由 AppErrorBoundary 全局兜底，本组件不吞异常。
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.title,
    required this.body,
    this.actions,
    this.bottomNav,
    this.floatingActionButton,
    this.builder,
  });
  final String? title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottomNav;
  final Widget? floatingActionButton;
  final Widget Function(BuildContext)? builder;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Scaffold(
          resizeToAvoidBottomInset: true,
          appBar: title == null
              ? null
              : AppBar(title: Text(title!), actions: actions),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacingSpec.pageInset),
              child: builder?.call(context) ?? body,
            ),
          ),
          bottomNavigationBar: bottomNav,
          floatingActionButton: floatingActionButton,
        ),
      );
}
