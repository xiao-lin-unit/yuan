import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';
import 'package:yuan/components/feedback/app_result.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';

/// 【所属模块】components/crosscutting · 横切能力（异常兜底）
/// 【实现功能】页面级构建期异常兜底，对应 ErrorWidget.builder；提供统一错误页与上报钩子，异步错误不在本层捕获。
/// 【使用限制】`install()` 必须在 runApp 之前调用一次且只一次（会替换全局 ErrorWidget.builder）；本组件包在 AppScaffold 之外；生产环境不要把堆栈原文展示给用户。
/// 【入参与结果】`AppErrorBoundary({required child, onError, builder})` 返回 child 子树；静态 `install({onError})` 注册全局错误页构建器。
/// 【异常与调用方处理】`onError` 回调自身抛出的异常不会被吞掉，调用方需自行 try/catch 上报逻辑；异步异常仍需 ViewModel 层自行 try/catch，本层不覆盖。
class AppErrorBoundary extends StatelessWidget {
  const AppErrorBoundary({
    super.key,
    required this.child,
    this.onError,
    this.builder,
  });
  final Widget child;
  final void Function(Object error, StackTrace stack)? onError;
  final Widget Function(BuildContext, Object error)? builder;

  static void install({void Function(Object error, StackTrace stack)? onError}) {
    ErrorWidget.builder = (FlutterErrorDetails details) {
      onError?.call(details.exception, details.stack ?? StackTrace.empty);
      return Theme(
        data: ThemeData(useMaterial3: true),
        child: Builder(
          builder: (context) => AppResult(
            status: AppContentStatus.error,
            title: AppL10n.error,
            description: details.exceptionAsString(),
          ),
        ),
      );
    };
  }

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: AppL10n.page,
        child: child,
      );
}
