import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'package:yuan/app_error_handling.dart';
import 'package:yuan/app_locale.dart';
import 'package:yuan/app_root.dart';
import 'package:yuan/components.dart';
import 'package:yuan/database/database_shell.dart';
import 'package:yuan/router/router_shell.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/theme.dart';


class YuanApp extends StatelessWidget {
  final ThemeController theme;
  // 列表里既有 ChangeNotifierProvider（共享账本），也有普通 Provider
  // （两个业务处理器），统一用 SingleChildWidget，不伪装成 ChangeNotifier。
  final List<SingleChildWidget> svc;
  const YuanApp({super.key, required this.theme, required this.svc});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ...svc,
        ],
        child: Consumer<ThemeController>(
          builder: (context, t, _) => MaterialApp.router(
            title: '裕安',
            // AppTheme 内部按 (seed, brightness, contrast) 缓存，
            // 切颜色时不会再重算整套 ColorScheme + 组件主题。
            theme: AppTheme.light(t.seed, contrast: t.contrast),
            darkTheme: AppTheme.dark(t.seed, contrast: t.contrast),
            themeMode: t.mode,

            // ── 框架级国际化 ────────────────────────────────────
            localizationsDelegates: AppLocale.delegates,
            supportedLocales: AppLocale.supportedLocales,

            // ── 主题过渡 ────────────────────────────────────────
            themeAnimationDuration: AppMotion.long,
            themeAnimationCurve: Curves.easeInOut,

            // 全软件唯一的全局装配点：包住整个 Navigator（含 Sheet 弹层
            // 所在的 Overlay）。当前负责系统字体缩放夹取；以后的横屏 /
            // 全局 ScrollConfiguration 也挂这里。工作逻辑、两条硬约束
            // 与「哪些参数该写在 MaterialApp 而不是这里」见 app_root.dart。
            builder: (_, child) => AppRoot(child: child),
            routerConfig: appRouter,
          )
    ));

  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 全局错误兜底：必须在任何 runApp 之前安装一次。
  // 三类回调的完整工作逻辑与边界见 app_error_handling.dart。
  installGlobalErrorHandlers();

  // 日历中文月份 / 星期：table_calendar 内部用 intl.DateFormat，
  // 中文符号数据要显式初始化，否则即使挂了本地化委托仍显示英文。
  // 失败只影响日历文案，不阻断启动，所以单独 try 而不并入主流程。
  try {
    await initializeDateFormatting(AppLocale.dateFormattingLocale, null);
  } catch (e) {
    debugPrint('⚠️ 日期本地化数据初始化失败: $e');
  }

  // Web 预览：sqflite 没有 Web 实现，path_provider 也不支持 Web，
  // 这里把 databaseFactory 换成 sqflite_common_ffi_web（IndexedDB 落 SQLite）。
  // 桌面端的 FFI 初始化仍留待启用（sqflite_common_ffi 目前只在 dev_dependencies）。
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }

  Database? db;

  try {
    db = await DatabaseService.instance.database;
    debugPrint('✅ 数据库就绪');
  } catch (e, st) {
    debugPrint('❌ 数据库初始化失败: $e');
    debugPrint(st.toString());
  }

  if (db == null) {
    runStartupFailure('本地数据初始化失败，请重启应用后重试。');
    return;
  }

  final themeController = ThemeController();
  await themeController.load();

  // ✅ 等用户数据加载完再 runApp，首帧不再闪空白
  final svc = await Services.initServices(db);

  runApp(YuanApp(theme: themeController, svc: svc));
}
