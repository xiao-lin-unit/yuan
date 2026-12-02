import 'package:material_ui/material_ui.dart';
import '../contracts/app_content_status.dart';
import '../crosscutting/app_l10n.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/feedback · 反馈 Holder
/// 【实现功能】反馈族唯一 context 入口，统一 message / success / error / warning / confirm / notify / loading；业务页面禁止直接调 showDialog 或 ScaffoldMessenger。
/// 【使用限制】默认实现读取当前 ThemeData 计算语义色；宿主可通过 AppFeedbackScope 注入自定义实现；HUD 必须成对 show:true/false，异常分支用 finally 关闭；异步后必须检查 context.mounted。
/// 【入参与结果】`of(BuildContext)` 返回 AppFeedback（永不为空）；`confirm(title, {content, danger})` 返回 Future<bool>；`notify(AppNotice)` 收应用内通知载荷；`loading({show})` 控制全局阻塞 HUD。
/// 【异常与调用方处理】`ScaffoldMessenger.maybeOf` 可能返回 null，默认实现已判空并静默跳过；`showDialog` 在 context 不可用时抛异常，调用方需自行 try/catch；HUD 的 Overlay 缺失时抛异常，调用方需自行保证在 MaterialApp 之下调用。宿主注入自定义实现时须实现全部 7 个方法（Dart 的 implements 不继承接口默认方法体，不能用 implements 只写 3 个）。
@immutable
class AppNotice {
  const AppNotice({required this.id, required this.title, this.body,
      this.level = AppFeedbackLevel.info, this.at, this.payload});
  final String id;
  final String title;
  final String? body;
  final AppFeedbackLevel level;
  final DateTime? at;
  final Object? payload;
}

abstract class AppFeedback {
  static AppFeedback of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<AppFeedbackScope>();
    return scope?.feedback ?? _DefaultFeedback(context);
  }

  void message(String text, {AppFeedbackLevel level = AppFeedbackLevel.info});
  void success(String text);
  void error(String text);
  void warning(String text);
  Future<bool> confirm(String title, {String? content, bool danger = false});
  void notify(AppNotice notice);
  void loading({bool show = true});
}

class AppFeedbackScope extends InheritedWidget {
  const AppFeedbackScope({
    super.key,
    required this.feedback,
    required super.child,
  });
  final AppFeedback feedback;

  @override
  bool updateShouldNotify(AppFeedbackScope oldWidget) =>
      oldWidget.feedback != feedback;
}

class _DefaultFeedback implements AppFeedback {
  _DefaultFeedback(this.context);
  final BuildContext context;

  static OverlayEntry? _hud;

  @override
  void message(String text, {AppFeedbackLevel level = AppFeedbackLevel.info}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final scheme = AppColorSpec.global(context);
    final bg = switch (level) {
      AppFeedbackLevel.error => scheme.errorContainer,
      AppFeedbackLevel.warning => scheme.tertiaryContainer,
      AppFeedbackLevel.success => scheme.secondaryContainer,
      AppFeedbackLevel.info => scheme.inverseSurface,
    };
    messenger.showSnackBar(SnackBar(content: Text(text), backgroundColor: bg));
  }

  /// Dart 的 `implements` 不继承接口里的默认方法体，四个转发方法必须显式写全。
  @override
  void success(String text) =>
      message(text, level: AppFeedbackLevel.success);

  @override
  void error(String text) => message(text, level: AppFeedbackLevel.error);

  @override
  void warning(String text) =>
      message(text, level: AppFeedbackLevel.warning);

  @override
  void notify(AppNotice notice) =>
      message(notice.title, level: notice.level);

  @override
  Future<bool> confirm(String title,
      {String? content, bool danger = false}) async {
    final scheme = AppColorSpec.global(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: content == null ? null : Text(content),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppL10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: danger
                ? FilledButton.styleFrom(
                    foregroundColor: scheme.onError,
                    backgroundColor: scheme.error)
                : null,
            child: Text(AppL10n.confirm),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  void loading({bool show = true}) {
    if (show) {
      if (_hud != null) return;
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay == null) return;
      final entry = OverlayEntry(
        builder: (_) => Positioned.fill(
          child: Semantics(
            label: AppL10n.loading,
            child: AbsorbPointer(
              absorbing: true,
              child: Container(
                color: Theme.of(context)
                    .colorScheme
                    .surface
                    .withAlpha(1),
                alignment: Alignment.center,
                child: const CircularProgressIndicator(),
              ),
            ),
          ),
        ),
      );
      overlay.insert(entry);
      _hud = entry;
    } else {
      _hud?.remove();
      _hud = null;
    }
  }
}
