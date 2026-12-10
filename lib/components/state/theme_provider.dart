import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_theme.dart';
import 'package:yuan/components/tokens/app_theme_variant.dart';

/// 【所属模块】components/state · 全局元组件（主题）
/// 【实现功能】8 主题 × 日/夜/跟随系统 × 3 档对比度的全局状态；按 `variant × brightness × contrastLevel` 缓存 ThemeData，新增主题零改组件。
/// 【使用限制】MaterialApp 的 `theme / darkTheme` 必须取 `light() / dark()` 的缓存对象引用，禁止在 build() 里调用 AppTheme.build；Selector 必须同时订阅 variant / mode / contrastLevel。
/// 【入参与结果】构造收可选 ThemeStore（默认 MemoryThemeStore）；`light() / dark()` 返回 ThemeData；`restore()` 异步读持久化；`setVariant / setMode / setContrast` 更新并清空相关缓存后 notifyListeners。
/// 【异常与调用方处理】`restore()` 的 store 异常原样上抛，调用方需自行 try/catch 并用默认主题继续启动；`setContrast` 只接受 0 / 0.5 / 1.0，其他值由调用方自行归一化。
abstract class ThemeStore {
  Future<(AppThemeVariant, ThemeMode, double)> read();
  Future<void> write(AppThemeVariant v, ThemeMode m, double c);
}

class MemoryThemeStore implements ThemeStore {
  MemoryThemeStore();
  (AppThemeVariant, ThemeMode, double) _v =
      (AppThemeVariant.brandBlue, ThemeMode.system, 0.0);
  @override
  Future<(AppThemeVariant, ThemeMode, double)> read() async => _v;
  @override
  Future<void> write(AppThemeVariant v, ThemeMode m, double c) async {
    _v = (v, m, c);
  }
}

class ThemeProvider extends ChangeNotifier {
  ThemeProvider({ThemeStore? store}) : store = store ?? MemoryThemeStore();

  final ThemeStore store;
  AppThemeVariant variant = AppThemeVariant.brandBlue;
  ThemeMode mode = ThemeMode.system;
  double contrastLevel = 0.0;

  final Map<String, ThemeData> _cache = <String, ThemeData>{};

  ThemeData light() => _cached(Brightness.light);
  ThemeData dark() => _cached(Brightness.dark);

  ThemeData _cached(Brightness b) {
    final key = '${variant.name}_${b.index}_${contrastLevel.toStringAsFixed(2)}';
    return _cache.putIfAbsent(
        key, () => AppTheme.build(variant, b, contrastLevel: contrastLevel));
  }

  Future<void> restore() async {
    final (v, m, c) = await store.read();
    variant = v;
    mode = m;
    contrastLevel = c;
    _cache.clear();
    notifyListeners();
  }

  void _persist() {
    _cache.clear();
    notifyListeners();
    // 持久化失败不阻断界面，由调用方在 store 实现里自行记录。
    store.write(variant, mode, contrastLevel);
  }

  void setVariant(AppThemeVariant v) { variant = v; _persist(); }
  void setMode(ThemeMode m) { mode = m; _persist(); }
  void setContrast(double level) { contrastLevel = level; _persist(); }
}
