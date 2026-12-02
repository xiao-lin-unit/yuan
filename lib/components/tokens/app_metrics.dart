
/// 【所属模块】components/tokens · 设计令牌（圆角 / 边框 / 动效 / 字阶 / 图标 / 断点）
/// 【实现功能】把圆角、边框宽度、动效时长、字号阶梯、图标尺寸与响应式断点收成一张表。
/// 【使用限制】组件不判断 `isDark`、不判断当前主题名；断点只由 MediaQuery.sizeOf 的宽度判定，导航与内容必须用同一个数。
/// 【入参与结果】全部为 `static const`；`AppTypeScale.maxTextScale` 由 AppRoot 夹取，`AppBreakpoint.is*` 收 double 宽度返回 bool。
/// 【异常与调用方处理】不抛异常；调用方需自行保证 `textScaleFactor` 上限由外壳统一夹取，组件内不再重复 clamp。
class AppRadius {
  const AppRadius._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, pill = 999;
}

/// 【镜像同步纪律】这里与 `styles/AppStroke.width` / `styles/spec/AppBorderSpec`
/// 是同一档线宽的两个视图（组件库不反向 import styles，避免库循环依赖）。
/// 三处数值必须一致，验证脚本会逐轮核对；改线宽请改 `AppStroke.width`。
class AppBorder {
  const AppBorder._();

  /// 常规划分线 / 容器描边：0.5dp，与项目 `AppStroke.width` 同档。
  static const double width = 0.5;

  /// 聚焦 / 选中线：1dp，与项目 `AppStroke.emphasisWidth` 同档。
  static const double widthFocused = 1;

  /// 进度圈描边：2dp。**不是边框**，只是以前误借了 `widthFocused`。
  /// 单独拆出来，线宽收细时不会把 loading 圈一起压成一根发丝。
  static const double progressStroke = 2;
}

class AppMotion {
  const AppMotion._();
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration mid = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
}

class AppTypeScale {
  const AppTypeScale._();
  static const double display = 28, headline = 24, title = 18;
  static const double body = 16, bodySm = 14;
  static const double label = 14, caption = 12;
  static const double maxTextScale = 1.3;
}

class AppIconSize {
  const AppIconSize._();
  static const double xs = 16, sm = 18, md = 20, lg = 24;
}

class AppBreakpoint {
  const AppBreakpoint._();
  static const double compact = 360, medium = 600, expanded = 840;
  static bool isPhone(double w) => w < medium;
  static bool isTablet(double w) => w >= medium && w < expanded;
  static bool isExpanded(double w) => w >= expanded;
}
