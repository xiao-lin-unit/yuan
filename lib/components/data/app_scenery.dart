import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';

/// 【所属模块】components/data · Hero 风景图背景
/// 【实现功能】把 Hero 卡包成「风景图 + 自上而下深色 scrim + 固定白字」的一层；未配图或资源缺失时自动回退，不抛异常、不改变布局。
/// 【使用限制】只用于 Hero 卡；**不要**包裹列表、Sheet 或输入框——配了图时会把子树 ColorScheme 的表面色改成透明、文字改成白色。内部 hero 组件一行都不用改。图片路径由业务侧从 `HeroBackgrounds` 传入，本组件不认页面 key。
/// 【入参与结果】`AppSceneryFrame(child: heroWidget, asset: HeroBackgrounds.of('accounts'))`；`asset` 为 `null` / 空串时**直接返回 child**（零 Theme 覆盖、零观感变化）。返回带圆角裁剪的 Widget，尺寸由 child 决定。
/// 【异常与调用方处理】图片未放入 / 未在 pubspec 声明 / 解码失败时，`Image.asset` 的 `errorBuilder` 回退到深色渐变底，不抛异常；调用方无需 try/catch。想换图改 `lib/styles/hero_backgrounds.dart`，不要改本文件。
class AppScenery {
  const AppScenery._();

  /// 资源缺失时的回退底色（深蓝灰渐变上下两档）。
  static const Color fallbackTop = Color(0xFF263744);
  static const Color fallbackBottom = Color(0xFF121E27);

  /// 图片之上恒定叠一层自上而下渐深的 scrim，保证白字在任何图片上都可读。
  static const Color scrimTop = Color(0x4D000000);
  static const Color scrimBottom = Color(0xB3000000);

  /// 风景模式下的固定文字色，不跟随系统明暗。
  static const Color onScenery = Color(0xFFFFFFFF);
  static const Color onSceneryMuted = Color(0xE6FFFFFF);
  static const Color onSceneryFaint = Color(0x99FFFFFF);
}

/// Hero 风景图外壳。
///
/// 【为什么不用改 hero 组件】hero 内部的 `AppSurface.card` /
/// `AppDecorations.card` 都只取 `ColorScheme` 角色色。这里用 `Theme` 把
/// 子树的 `surfaceContainerLow` 设为透明、`onSurface` / `onSurfaceVariant`
/// 设为固定白，于是卡片背景透出风景图、文字自动变白，`AppMetricCard` /
/// `AppSummaryHero` / `AppMetricStrip` 全部零改动。
///
/// 【没配图 = 完全不介入】`asset == null` 时直接 `return child`，
/// 不建 Stack、不覆盖 Theme、不加 ClipRRect：详情页等未配置的 Hero
/// 与改造前逐像素一致，不会因为「预留配置能力」而被动换肤。
///
/// 【为什么不会崩】`Image.asset` 自带 `errorBuilder`：图没放、路径写错、
/// 解码失败都回退到深色渐变底；scrim 与白字在两种情况下都成立。
class AppSceneryFrame extends StatelessWidget {
  const AppSceneryFrame({
    super.key,
    required this.child,
    this.asset,
    this.borderRadius = AppRadius.md,
  });

  final Widget child;
  final String? asset;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final String? path = asset;
    if (path == null || path.isEmpty) return child;

    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;

    // 只覆盖「卡面」这一档设为透明让风景图透出，前景改固定白；
    // 语义色（primary / error / tertiary）保持原样，金额正负色不被洗掉。
    final ColorScheme sceneryScheme = cs.copyWith(
      surfaceContainerLow: Colors.transparent,
      onSurface: AppScenery.onScenery,
      onSurfaceVariant: AppScenery.onSceneryMuted,
      outlineVariant: AppScenery.onSceneryFaint,
    );

    // ThemeData.copyWith 不会重算派生主题：Hero 里的 ⓘ 说明弹层、Tooltip、
    // SnackBar 若沿用原浅色 dialogTheme，会出现「白字 + 浅底」。
    // 这里把三类浮层一并切到深色底 + 白字，保证局部 Theme 自洽。
    final ThemeData scenic = theme.copyWith(
      colorScheme: sceneryScheme,
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: AppScenery.fallbackTop,
        titleTextStyle: theme.dialogTheme.titleTextStyle
            ?.copyWith(color: AppScenery.onScenery),
        contentTextStyle: theme.dialogTheme.contentTextStyle
            ?.copyWith(color: AppScenery.onSceneryMuted),
      ),
      tooltipTheme: theme.tooltipTheme.copyWith(
        textStyle: theme.tooltipTheme.textStyle
            ?.copyWith(color: AppScenery.onScenery),
        decoration: BoxDecoration(
          color: AppScenery.fallbackBottom,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      snackBarTheme: theme.snackBarTheme.copyWith(
        backgroundColor: AppScenery.fallbackBottom,
        contentTextStyle: theme.snackBarTheme.contentTextStyle
            ?.copyWith(color: AppScenery.onScenery),
      ),
    );

    return Theme(
      data: scenic,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Stack(
          children: <Widget>[
            // ① 风景图；缺资源时回退深色渐变，Stack 尺寸不变。
            Positioned.fill(
              child: Image.asset(
                path,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        AppScenery.fallbackTop,
                        AppScenery.fallbackBottom,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // ② 恒定 scrim：无论有没有图都压一层，白字始终可读。
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      AppScenery.scrimTop,
                      AppScenery.scrimBottom,
                    ],
                  ),
                ),
              ),
            ),
            // ③ 原 Hero 组件：卡面透明、文字白，内部逻辑一行未改。
            child,
          ],
        ),
      ),
    );
  }
}
