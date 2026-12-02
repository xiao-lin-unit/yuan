import 'package:material_ui/material_ui.dart';

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/app_typography.dart';

// ── 组件私有尺寸（只服务本文件，全部引用全局令牌）───────────────
const double _kActionRowHeight = kMinTapTarget;
const double _kActionGap = AppSpacingSpec.gapXxs;

/// **Home 页**（底导 / 侧边 rail 直接打开的 5 个页面之一）的统一套用组件。
///
/// ── 为什么要单独封装，而不是复用 AppPageScaffold ──────────────────
/// `AppPageScaffold` 是「二级功能页」骨架：带 `title` + 返回箭头 + actions，
/// 适合分类管理、账户明细这类 `context.push` 进去的页面。
/// 而 Home 页本身就在底导上，**导航栏已经说明这是哪个页面**，顶上再放
/// 一行「账户 / 返回」是重复信息，还把首屏最值钱的一块让给了标题栏。
/// 所以 Home 页用本组件：
///   · 不渲染 AppBar、不渲染返回按钮；标题是**可选的**，且与右上角
///     动作合并在同一行，不单独占一段留白；
///   · 顶部只保留这一个 48dp 动作行；
///   · 首屏第一块内容直接是大幅摘要卡（[hero]），视觉重心落在数字上。
///
/// ── 结构嵌套（与功能页共用同一套限宽 / 断点）─────────────────────
/// ```
/// AppShell（全局唯一 Scaffold + 断点导航 + 键盘根开关）
///  └ AppHomePage（页级：动作行 / 滚动内容 / 可选固定底部）
///     ├ _HomeActionRow        ← 静态，左侧可选标题 + 右侧动作，无返回
///     ├ Expanded → 限宽列 → SingleChildScrollView
///     │    ├ hero             ← 顶部摘要（随内容滚动）
///     │    └ child            ← AppFunctionSection / AppStatBar / 业务列表
///     └ bottom（可选）        ← 固定，不随内容滚
/// ```
/// 二级页仍用 `AppPageScaffold`，两者只是「有没有标题栏」的差别，
/// 限宽、背景、SafeArea、固定底部槽位的规则完全一致，不写第二套数值。
///
/// ── 静态优先 ────────────────────────────────────────────────────
/// 所有内容、文案、回调构造期传入；本组件不持有任何状态、不注册监听、
/// 没有 Notifier / 跨帧回调。
///
/// 【唯一一处动态布局，工作逻辑】与 AppShell / AppPageScaffold 同源：
///   1. `MediaQuery.sizeOf(context).width` 读**整个 view 的宽度**
///      （刻意不用 LayoutBuilder：宽屏时 body 是 `Row([rail, 分隔线,
///      Expanded(页面)])`，页面局部宽度已被 rail 扣掉，用局部约束判档会
///      出现「导航 expanded、内容 medium」的错位）；
///   2. `AppLayout.windowSizeOf` → compact / medium / expanded；
///   3. `AppLayout.contentMaxWidthFor` 取内容列上限，导航与内容永远同档；
///   4. 窗口 resize / 旋转 / 分屏时 MediaQuery 自动触发 rebuild，
///      无需注册监听。非有限宽度按 compact 处理（边界见 AppLayout 注释）。
class AppHomePage extends StatelessWidget {
  const AppHomePage({
    super.key,
    required this.child,
    this.title,
    this.hero,
    this.actions,
    this.bottom,
    this.floating,
    this.scrollable = true,
    this.padding,
  });

  /// 首屏标题。**不单独占一段**：与右上角 [actions] 合并在同一个 48dp
  /// 动作行里，省掉「标题段 + 动作行」两层重复的上下留白。
  /// 不传时动作行仍只有右侧按钮，布局与改造前逐像素一致。
  /// 白话说明交给 [hero] 的 caption，不再叠第二行小字。
  final String? title;

  /// 页面主体（分区、列表、说明）。
  final Widget child;

  /// 首屏摘要卡，放在滚动区最上方。为 null 时内容从顶部留白开始。
  final Widget? hero;

  /// 右上角动作（新增 / 更多）。**只放动作，不放标题与返回**。
  /// 为 null 时连动作行都不渲染，首屏完全交给 [hero]。
  final List<Widget>? actions;

  /// 固定底部区（快捷记一笔等）。位于滚动区之外，键盘弹出时随
  /// 外层唯一 Scaffold 的 resize 一起上移。
  final Widget? bottom;

  /// 右下角悬浮层（`AppFloatingActions` 之类）。由本组件的 Stack +
  /// Positioned 定位，组件自己不定位；与 [bottom] 不要同时传。
  /// 为 null 时布局与改造前逐像素一致。
  final Widget? floating;

  final bool scrollable;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final EdgeInsetsGeometry effectivePadding = padding ??
        const EdgeInsets.fromLTRB(
          AppSpacingSpec.gapMd,
          AppLayout.pageTop,
          AppSpacingSpec.gapMd,
          AppLayout.pageBottom,
        );

    // ★ 唯一动态点：view 宽度 → 档位 → 内容列上限（理由见类注释）。
    final AppWindowSize size =
        AppLayout.windowSizeOf(MediaQuery.sizeOf(context).width);
    final double maxWidth = AppLayout.contentMaxWidthFor(size);

    final Widget scrollBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ?hero,
        child,
      ],
    );

    final Widget content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: scrollable
            ? SingleChildScrollView(padding: effectivePadding, child: scrollBody)
            : Padding(padding: effectivePadding, child: scrollBody),
      ),
    );

    // Stack 只为把 [floating] 叠到右下角；主体用 Positioned.fill 拿 tight
    // 约束，Column 里的 Expanded 才有确定高度。不传 floating 时 Stack 里
    // 只有一个 Positioned.fill(Column)，与改造前逐像素一致，其它 Home 页零影响。
    return ColoredBox(
      color: AppColorSpec.global(context).surface,
      child: SafeArea(
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if ((actions != null && actions!.isNotEmpty) ||
                      title != null)
                    _HomeActionRow(
                      actions: actions ?? const <Widget>[],
                      title: title,
                    ),
                  Expanded(child: content),
                  if (bottom != null)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: bottom!,
                      ),
                    ),
                ],
              ),
            ),
            // 右下角悬浮层：与 AppPageScaffold 同一套定位，不读 viewInsets、
            // 不做第二层键盘避让。与 [bottom] 不要同时传，会重叠。
            if (floating != null)
              Positioned(
                right: AppSpacingSpec.gapMd,
                bottom: AppSpacingSpec.gapMd,
                child: floating!,
              ),
          ],
        ),
      ),
    );
  }
}

/// 首屏动作行：左侧放可选标题，右侧放动作，共用同一行 48dp。
///
/// 把标题收进来后，首屏不再有「标题段 + 动作行」两段叠出来的上下留白；
/// 标题单行 22px，即使系统字号被 AppRoot 放大到 1.3 倍也仍在 48dp 内。
/// 左右内距与页面内容列对齐（16dp），不再缩在 12dp 里。
class _HomeActionRow extends StatelessWidget {
  const _HomeActionRow({required this.actions, this.title});

  final List<Widget> actions;
  final String? title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapMd,
          vertical: AppSpacingSpec.gapXxs,
        ),
        child: SizedBox(
          height: _kActionRowHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (title != null)
                Expanded(
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.appText.homeTitle,
                  ),
                ),
              for (var i = 0; i < actions.length; i++) ...<Widget>[
                if (i > 0 || title != null) const SizedBox(width: _kActionGap),
                actions[i],
              ],
            ],
          ),
        ),
      );
}
