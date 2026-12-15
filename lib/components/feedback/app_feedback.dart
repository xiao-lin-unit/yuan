import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/contracts/app_content_status.dart';
import 'package:yuan/components/crosscutting/app_error_text.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart' show AppIconSize;

/// 【所属模块】components/feedback · 反馈 Holder
/// 【实现功能】反馈族唯一 context 入口，统一 message / success / error / warning / confirm / notify / loading；业务页面禁止直接调 showDialog 或 ScaffoldMessenger。SnackBar 色对统一从 `AppColorSpec.feedback(context)` 取（⑥ 反馈浮层色组），四档共用主题色底、语义靠 accent 图标表达；**所有文案先经 `AppErrorText.sanitize` 清洗**，杜绝 `Invalid argument(s)` / `Bad state` 等 Dart 运行时英文前缀漏到界面。
/// 【使用限制】默认实现读取当前 ThemeData 计算色对；**背景与文字必须成对取同一档 `AppFeedbackTone`**，不得只设 backgroundColor 而让文字继承 `snackBarTheme.contentTextStyle`（那是 `onInverseSurface` 白字，配浅色容器底会看不清）。宿主可通过 AppFeedbackScope 注入自定义实现；HUD 必须成对 show:true/false，异常分支用 finally 关闭；异步后必须检查 context.mounted。
/// 【入参与结果】`of(BuildContext)` 返回 AppFeedback（永不为空）；`confirm(title, {content, danger})` 返回 `Future<bool>`；`notify(AppNotice)` 收应用内通知载荷；`loading({show})` 控制全局阻塞 HUD。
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

  /// 【所属模块】components/feedback · SnackBar 提示
  /// 【实现功能】按 [level] 从 ⑥ 反馈浮层色组取一档色对，显式把文字染成该档
  ///   foreground、把 SnackBar 染成该档 background，并在左侧放一个 accent 语义
  ///   图标；四档共用主题色底，语义由图标与图标色表达。
  /// 【使用限制】必须成对使用同一 `AppFeedbackTone` 的 background / foreground；
  ///   **不要**依赖 `SnackBarThemeData.contentTextStyle`（全局是 `onInverseSurface`
  ///   白字，配浅色容器底对比度不足）。想让 error 回到红底，把下面
  ///   `AppColorSpec.feedback(context)` 改成 `semanticTone: true` 即可。
  /// 【入参与结果】[text] 必填；[level] 选填默认 info。无返回值；成功时显示一条
  ///   SnackBar。`ScaffoldMessenger.maybeOf(context)` 为 null 时静默跳过，调用方
  ///   不应据此判断「用户已看到提示」。
  /// 【异常与调用方处理】不抛异常；无 ScaffoldMessenger 时静默返回。调用方
  ///   仍应优先用 `AppErrorText.of(e)` 生成文案；本方法内的 `AppErrorText.sanitize` 是**兜底
  ///   总闸**，即便调用点漏改写了 `'$e'`，英文前缀也会被抹掉、不会显示给用户。
  @override
  void message(String text, {AppFeedbackLevel level = AppFeedbackLevel.info}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    // ⑥ 反馈浮层色：底 / 字严格配对。旧实现只给了 errorContainer 浅粉底，
    // 文字却继承全局 snackBarTheme 的 onInverseSurface（日间白字）→ 看不清。
    final AppFeedbackColors fb = AppColorSpec.feedback(context);
    final AppFeedbackTone tone = switch (level) {
      AppFeedbackLevel.error => fb.error,
      AppFeedbackLevel.warning => fb.warning,
      AppFeedbackLevel.success => fb.success,
      AppFeedbackLevel.info => fb.info,
    };
    final IconData icon = switch (level) {
      AppFeedbackLevel.error => AppIcons.error,
      AppFeedbackLevel.warning => AppIcons.warning,
      AppFeedbackLevel.success => AppIcons.check,
      AppFeedbackLevel.info => AppIcons.about,
    };

    // 用户可见文案总闸：无论调用方写的是 AppErrorText.of(e)、'$e' 还是
    // e.toString()，这里再清洗一次，界面不出现 Dart 运行时英文前缀 / 堆栈。
    final String display = AppErrorText.sanitize(text);

    messenger.showSnackBar(
      SnackBar(
        backgroundColor: tone.background,
        content: Row(
          children: <Widget>[
            Icon(icon, color: tone.accent, size: AppIconSize.medium),
            const SizedBox(width: AppSpacingSpec.gapSm),
            Expanded(
              child: Text(
                display,
                style: TextStyle(color: tone.foreground),
              ),
            ),
          ],
        ),
      ),
    );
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
