import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuan/components/components.dart' as kit;

import 'package:yuan/settings.dart';
import 'package:yuan/styles/color_math.dart';
import 'package:yuan/styles/theme_tokens.dart';

/// 主题装配。
///
/// 按 (seed, brightness, contrast) 缓存 ThemeData。
class AppTheme {
  AppTheme._();

  static final Map<String, ThemeData> _cache = <String, ThemeData>{};
  static const int _cacheLimit = 48;

  static ThemeData light(Color seed, {double contrast = 0}) =>
      _get(seed, Brightness.light, contrast);

  static ThemeData dark(Color seed, {double contrast = 0}) =>
      _get(seed, Brightness.dark, contrast);

  /// 【所属模块】theme · 主题装配
  /// 【实现功能】全库唯一的**色板生成**真源：`ColorScheme.fromSeed` →
  ///   `boostContrast` → `soften`。`_build` 与 `effectivePrimary` 共用，
  ///   保证「主题预览里看到的色块」与「界面实际生效的 primary」是同一颗色。
  /// 【使用限制】不要在 `build()` 里拿它现算整树 ThemeData（完整主题仍只走
  ///   [light] / [dark] 的缓存）；只想取一个代表色时用 [effectivePrimary]。
  /// 【入参与结果】`(seed, brightness, contrast)` 返回 ColorScheme；`contrast`
  ///   只影响 onSurface / outline 一类前景，不改变 primary。
  /// 【异常与调用方处理】不抛异常；任意 ARGB 种子均可，调用方无需 try/catch。
  static ColorScheme schemeFor(
    Color seed,
    Brightness brightness,
    double contrast,
  ) {
    final base = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    // soften 只留一层极轻饱和上限，不再把主题色压成灰白（见 ColorMath.soften）。
    return ColorMath.soften(ColorMath.boostContrast(base, contrast));
  }

  static final Map<String, Color> _primaryCache = <String, Color>{};

  /// 【所属模块】theme · 主题装配
  /// 【实现功能】返回某个种子色在当前明暗 / 对比度下**实际生效**的
  ///   `cs.primary`，供主题选择弹层的 swatch 使用，消除「预览是鲜红、
  ///   界面却是灰粉」的落差。
  /// 【使用限制】只用于「代表色」展示，不要拿它当完整主题；结果按
  ///   (seed, brightness, contrast) 缓存，随 [clearCache] 一起清理。
  /// 【入参与结果】`(seed, brightness, contrast)` 返回 Color，永不为空。
  /// 【异常与调用方处理】不抛异常；调用方须用当前 ThemeController 的
  ///   `isDark(context)` / `contrast` 传参，传错只会让色块差一档、不影响功能。
  static Color effectivePrimary(
    Color seed,
    Brightness brightness,
    double contrast,
  ) {
    final key =
        '${seed.toARGB32()}_${brightness.index}_${contrast.toStringAsFixed(2)}';
    return _primaryCache.putIfAbsent(
      key,
      () => schemeFor(seed, brightness, contrast).primary,
    );
  }

  static ThemeData _get(Color seed, Brightness brightness, double contrast) {
    final key =
        '${seed.toARGB32()}_${brightness.index}_${contrast.toStringAsFixed(2)}';
    final cached = _cache[key];
    if (cached != null) return cached;
    if (_cache.length >= _cacheLimit) _cache.clear();
    final built = _build(seed, brightness, contrast);
    _cache[key] = built;
    return built;
  }

  static ThemeData _build(Color seed, Brightness brightness, double contrast) {
    // 色板生成收成 [schemeFor] 一个真源：主题预览 swatch 也调它，
    // 保证「设置里看到的色块」与「界面实际生效的 cs.primary」严格一致。
    final cs = schemeFor(seed, brightness, contrast);
    final tokens = AppThemeTokens.fromScheme(cs, seed);
    // 组件库的 AppTokens 与项目定制的 AppThemeTokens 并存于同一个
    // extensions 列表（不同类型，互不覆盖）。注册后 AppTokens.of(context)
    // 直接读本扩展，主题切换带补间动画；不注册时会从当前 ColorScheme
    // 现场派生，功能正确但无插值。两者都由同一个 cs 计算，绝不脏色。
    final kitTokens =
        kit.AppTokens.fromScheme(cs, kit.AppPalette.functional(brightness));

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      extensions: <ThemeExtension<dynamic>>[tokens, kitTokens],

      scaffoldBackgroundColor: cs.surface,
      canvasColor: cs.surface,
      fontFamily: defaultFont,
      fontFamilyFallback: defaultFontFallback,

      textTheme: ThemeSetting.textTheme.apply(
        bodyColor: cs.onSurface,
        displayColor: cs.onSurface,
        decorationColor: cs.onSurface,
      ),
      primaryTextTheme: ThemeSetting.textTheme.apply(
        bodyColor: cs.onPrimary,
        displayColor: cs.onPrimary,
      ),

      appBarTheme: ThemeSetting.appBarTheme(cs),
      navigationBarTheme: ThemeSetting.navigationBarTheme(cs),
      navigationRailTheme: ThemeSetting.navigationRailTheme(cs),
      elevatedButtonTheme: ThemeSetting.elevatedButtonTheme(cs, tokens),
      textButtonTheme: ThemeSetting.textButtonTheme(cs),
      outlinedButtonTheme: ThemeSetting.outlinedButtonTheme(cs, tokens),
      inputDecorationTheme: ThemeSetting.inputDecorationTheme(cs, tokens),
      cardTheme: ThemeSetting.cardTheme(cs, tokens),
      listTileTheme: ThemeSetting.listTileTheme(cs, tokens),
      iconTheme: ThemeSetting.iconTheme(cs),
      dividerTheme: ThemeSetting.dividerTheme(tokens),
      bottomSheetTheme: ThemeSetting.bottomSheetTheme(cs, tokens),
      dialogTheme: ThemeSetting.dialogTheme(cs),
      snackBarTheme: ThemeSetting.snackBarTheme(cs),
      tooltipTheme: ThemeSetting.tooltipTheme(cs),

      // ── 第二批：圆角 / 间距 / 选中态统一接管 ──────────────────
      // 这些控件默认虽跟随 colorScheme，但圆角档位与内边距和项目里的
      // 卡片 / 列表 / 按钮对不上；现在全部从同一套令牌派生。
      chipTheme: ThemeSetting.chipTheme(cs, tokens),
      tabBarTheme: ThemeSetting.tabBarTheme(cs, tokens),
      floatingActionButtonTheme: ThemeSetting.floatingActionButtonTheme(cs),
      drawerTheme: ThemeSetting.drawerTheme(cs, tokens),
      datePickerTheme: ThemeSetting.datePickerTheme(cs, tokens),
      popupMenuTheme: ThemeSetting.popupMenuTheme(cs, tokens),
      segmentedButtonTheme: ThemeSetting.segmentedButtonTheme(cs, tokens),
      badgeTheme: ThemeSetting.badgeTheme(cs),
      progressIndicatorTheme: ThemeSetting.progressIndicatorTheme(cs),

      // Switch / Checkbox / Radio / Slider 故意不设置：
      // 传空 ThemeData 会把 M3 的内建样式覆盖掉。

      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      pageTransitionsTheme: ThemeSetting.pageTransitionsTheme,
    );
  }

  static void clearCache() {
    _cache.clear();
    _primaryCache.clear();
  }
}

class ThemeController extends ChangeNotifier {
  static const _kMode = 'theme_mode';
  static const _kSeed = 'theme_seed';
  static const _kSeedKey = 'theme_seed_key';
  static const _kContrast = 'theme_contrast';

  ThemeMode _mode = defaultMode;
  Color _seed = defaultColor;
  String _seedKey = 'blue';
  double _contrast = 0;

  ThemeMode get mode => _mode;
  Color get seed => _seed;
  String get seedKey => _seedKey;
  double get contrast => _contrast;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();

    final modeIndex = p.getInt(_kMode);
    _mode = (modeIndex != null &&
            modeIndex >= 0 &&
            modeIndex < ThemeMode.values.length)
        ? ThemeMode.values[modeIndex]
        : defaultMode;

    final seedValue = p.getInt(_kSeed);
    if (seedValue != null) _seed = Color(seedValue);
    _seedKey = p.getString(_kSeedKey) ?? ColorSetting.keyOf(_seed) ?? 'blue';
    _contrast = (p.getDouble(_kContrast) ?? 0).clamp(0.0, 2.0).toDouble();

    notifyListeners();
  }

  /// 判明暗要考虑 system 模式。旧版 `t.mode == ThemeMode.light`
  /// 把「跟随系统」永远当成暗色，外观按钮的图标和文案都是反的。
  bool isDark(BuildContext context) {
    switch (_mode) {
      case ThemeMode.dark:
        return true;
      case ThemeMode.light:
        return false;
      case ThemeMode.system:
        return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    }
  }

  /// 与「保存资料」一致：先 await 写盘成功，再改内存并通知，
  /// 不做乐观更新，避免主题设置重启后回退。
  Future<void> setMode(ThemeMode m) async {
    if (_mode == m) return;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kMode, m.index);
    _mode = m;
    notifyListeners();
  }

  Future<void> setSeed(Color c, {String? key}) async {
    if (_seed.toARGB32() == c.toARGB32() && key == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kSeed, c.toARGB32());
    final nextKey = key ?? ColorSetting.keyOf(c) ?? 'custom';
    await p.setString(_kSeedKey, nextKey);
    _seed = c;
    _seedKey = nextKey;
    notifyListeners();
  }

  /// 按预设 key 切换主题色，供「主题颜色」选择弹层使用。
  ///
  /// key → Color 的映射收在主题层，业务层只传用户选中的标识；
  /// 选中当前色时直接返回，避免无意义的 SharedPreferences 写入与
  /// 整棵树重建。setSeed 本身仍是「先写盘成功再改内存」的 await 链路。
  Future<void> setSeedKey(String key) async {
    final next = ColorSetting.themeColor(key);
    if (_seedKey == key && _seed.toARGB32() == next.toARGB32()) return;
    await setSeed(next, key: key);
  }

  /// 在预设色板里循环。
  ///
  /// 【我的】→ 主题 已改为打开 SelectSheetContent 单选确认，
  /// 这里保留作为兼容 API / 快捷调用，不再是菜单入口。
  Future<void> cycleSeed() async {
    final next = ColorSetting.nextKey(_seedKey);
    await setSeed(ColorSetting.themeColor(next), key: next);
  }

  Future<void> toggleMode(BuildContext context) =>
      setMode(isDark(context) ? ThemeMode.light : ThemeMode.dark);

  /// 0 标准 / 1 中对比 / 2 高对比
  Future<void> setContrast(double level) async {
    final next = level.clamp(0.0, 2.0).toDouble();
    if (_contrast == next) return;
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kContrast, next);
    _contrast = next;
    notifyListeners();
  }
}
