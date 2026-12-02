import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/components.dart' show AppDialog;

import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 口径 / 提示文案的**点开式**弹框。
///
/// 项目里以前把解释性说明整段常驻在数字下方、卡片底部或提示条里，
/// 既占版面又让「主角数字」和「说明」挤在同一层。现在统一收进这个小
/// ⓘ：桌面 hover / 长按走 Tooltip，点击走一个中性的小弹框。
Future<void> showInfoTipDialog(
  BuildContext context, {
  String? title,
  required String message,
}) =>
    AppDialog.show<void>(
      context,
      title: title,
      content: Text(message),
      dismissLabel: '知道了',
    );

/// 紧跟在 label 旁的小 ⓘ 图标。
///
/// 【整体化口径】「文字 + ⓘ」应当算**一个整体**：整体内部只留一个空格
/// （[_kGap] = 4dp），整体**外侧**零留白，两侧留白一律由父级 Padding /
/// 居中控制。这样统计格、Hero 提示位里 `Flexible(Text) + AppInfoTip`
/// 这一组才能真正居中，而不是被 ⓘ 右边的空白推得偏左。
///
/// ── 为什么换掉 IconButton ────────────────────────────────────
/// 原来 `IconButton` 的 `BoxConstraints(minWidth: 28)` 会把 14dp 图标
/// **居中**在 28dp 热区里，左右各 7dp；上一版改成非对称 2/12dp，虽贴近了
/// 文字，但 12dp 仍在远离文字的一侧、照常计入整体宽度，ⓘ 右侧还是空一大截
/// （截图里那个「两侧都有大量留白」）。只要继续用 `IconButton`，
/// `constraints` 就同时是「布局宽度」和「点击热区」，没法让布局收紧。
/// 本版改用 `GestureDetector` + 固定尺寸 [SizedBox]：布局占位只有
/// `图标 + 一个空格`，外侧零多余留白。
///
/// 视觉上只有 [size]（默认 14dp）一圈淡灰线，不抢文字；`emphasized` 之类的
/// 强调形态刻意不做 —— 参考页面里这些图标全都同色同大小，提示不该变成焦点。
class AppInfoTip extends StatelessWidget {
  const AppInfoTip({
    super.key,
    required this.message,
    this.title,
    this.size = AppIconSize.small,
    this.iconLeadsLabel = false,
  });

  /// 点开后展示的完整说明。
  final String message;

  /// 弹框标题；不传就只显示正文。
  final String? title;

  final double size;

  /// ⓘ 是否位于 label **之前**（提示条行首）。默认 false = ⓘ 跟在 label 后
  /// （统计格 / Hero 提示位 / 副指标 / 信息网格 4 处）。只决定 [_kGap] 落在
  /// 图标左侧还是右侧，**贴文字的那一侧留一个空格，背文字的那一侧为 0**。
  final bool iconLeadsLabel;

  /// 文字与 ⓘ 之间：一个空格 = 规格层最小档 `gapXxs` = 4dp。
  static const double _kGap = AppSpacingSpec.gapXxs;

  /// 点击区高度取规格层 `gapXl`(32)。横向不再补到 28dp，避免把多余
  /// 留白算进「文字 + ⓘ」整体的右边界；纵向 32dp 保证手指点得到。
  static const double _kTapHeight = AppSpacingSpec.gapXl;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    return Tooltip(
      message: message,
      child: Semantics(
        button: true,
        child: GestureDetector(
          // opaque：整块透明区域都接收点击，不只图标笔画。
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(
            showInfoTipDialog(context, title: title, message: message),
          ),
          // 布局占位只有 4 + 14 = 18dp；父 Row 不再被 28dp 撑开，
          // 「文字 + ⓘ」整体的两侧留白完全交给父级。
          child: SizedBox(
            width: size + _kGap,
            height: _kTapHeight,
            child: Align(
              // label 在前 → 图标靠右、空格留在左边；
              // ⓘ 在前 → 图标靠左、空格留在右边。背文字一侧永远 0。
              alignment: iconLeadsLabel
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: Icon(
                AppIcons.about,
                size: size,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
