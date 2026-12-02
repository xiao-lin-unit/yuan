import 'package:yuan/components/tokens/app_metrics.dart' as kit;
import 'package:yuan/styles/theme_tokens.dart' show AppRadius;

/// 【所属模块】styles/spec · 圆角规格（按组件语义统一配置）
/// 【实现功能】把项目两档圆角体系收成一张表：
///   · 项目视觉微调档 `AppRadius`（10/14/20/24/28）→ 装饰总源 / Chip / Sheet；
///   · 组件库规范档 `kit.AppRadius`（4/8/12/16/999）→ AppSurface 系列。
///   两者数值不重合是**有意保留**的，强行对齐会改掉已定稿的观感，
///   所以这里按组件分别登记，不合并成一个 `card` 值。
/// 【使用限制】组件只按自己的体系取对应项，不要交叉混用；禁止再写
///   `BorderRadius.circular(魔法数)`。改圆角只改这里一处。
/// 【入参与结果】全部 `static const double`；传给 `BorderRadius.circular`
///   或 `RoundedRectangleBorder`，与 BuildContext 无关。
/// 【异常与调用方处理】不抛异常；调用方需自行保证圆角与外层 Clip 行为一致
///   （裁剪与否由组件自己决定，本表不提供 clip 开关）。
abstract final class AppRadiusSpec {
  const AppRadiusSpec._();

  // ── 项目视觉微调档（AppDecorations / Chip / Sheet / Dialog） ──────
  /// 【统一配置标准】下列 5 档与 `styles/AppRadius` 同名同值，业务代码一律写
  /// `AppRadiusSpec.xxx`，不再直接写 `AppRadius.xxx`：
  ///   small=10 / itemLoose=14 / hero=20 / sheet=24 / dialog=28。
  /// card / item / field / chip 是**组件语义别名**（卡片、列表项、输入框、快筛
  /// 都用 10），不是项目档位名，数值沿用上一轮定稿，禁止改动。
  static const double small = AppRadius.small;
  static const double card = AppRadius.small;
  static const double item = AppRadius.small;
  static const double field = AppRadius.small;
  static const double chip = AppRadius.small;
  static const double sheet = AppRadius.sheet;
  static const double dialog = AppRadius.dialog;

  /// 宽松档：大卡 20 / 列表项 14。项目档 `AppRadius.card` / `AppRadius.item`
  /// 统一映射到这两项，保证机械迁移后观感逐像素不变。
  static const double hero = AppRadius.card;
  static const double itemLoose = AppRadius.item;

  // ── 组件库规范档（AppSurface / 搜索框 / 徽章） ──────────────────
  /// 与 `components/tokens/AppRadius` 同名档位一一对应：md=12 / sm=8 /
  /// xs=4 / lg=16 / pill=999。组件库内部也统一写 `AppRadiusSpec.surface*`。
  static const double surfaceCard = kit.AppRadius.md;
  static const double surfaceTile = kit.AppRadius.sm;
  static const double surfaceBadge = kit.AppRadius.xs;
  static const double surfaceLarge = kit.AppRadius.lg;
  static const double pill = kit.AppRadius.pill;
}
