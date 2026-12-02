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
/// 视觉上只有 [size]（默认 14dp）一圈淡灰线，不抢文字；点击热区扩到
/// 28dp，保证手指点得到。`emphasized` 之类的强调形态刻意不做 —— 参考
/// 页面里这些图标全都同色同大小，提示不该变成视觉焦点。
///
/// 间距口径：ⓘ 是「跟着 label」的从属图标，不是独立按钮。原来
/// `padding: EdgeInsets.zero` 下 14dp 图标在 28dp 热区里**居中**，
/// 左右各留 7dp，紧跟文字时看起来隔了一大截。现在改成非对称 padding：
/// 与文字相邻的一侧只留 2dp，剩余 12dp 全部放到远离文字的一侧，
/// 2 + 14 + 12 正好补满 28dp 热区，图标不产生居中偏移、点击热区不变。
/// 两种取值都由规格层档位派生，不在组件里写魔法数。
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

  /// ⓘ 是否位于 label **之前**（提示条行首图标）。默认 false = ⓘ 跟在
  /// label 之后（统计格 / Hero 提示位 / 信息网格等 4 处）。两种位置下
  /// 图标与文字的间距都是 [_kGap]，不会把留白推到文字那一侧。
  final bool iconLeadsLabel;

  /// 与文字相邻的间距：规格层最小档 `gapXxs`(4) 折半 = 2dp。
  static const double _kGap = AppSpacingSpec.gapXxs / 2;

  /// 远离文字一侧的补齐留白：`gapSm` = 12dp；与 [_kGap] 合计 14dp，
  /// 正好把 14dp 图标补满 28dp 热区。
  static const double _kTail = AppSpacingSpec.gapSm;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    return Tooltip(
      message: message,
      child: IconButton(
        // 不传 IconButton 自带的 tooltip：外层 Tooltip 已经负责 hover /
        // 长按，重复包一层会出现两个浮层。
        icon: Icon(AppIcons.about, size: size, color: cs.onSurfaceVariant),
        onPressed: () => unawaited(
          showInfoTipDialog(context, title: title, message: message),
        ),
        // 非对称留白：贴文字一侧 2dp，另一侧 12dp 补齐热区。
        // 去掉 visualDensity.compact —— 它会偷偷把 28dp 约束压成 26dp，
        // 让上面 2+14+12 的精确配比失效、图标重新产生居中偏移。
        padding: EdgeInsets.only(
          left: iconLeadsLabel ? _kTail : _kGap,
          right: iconLeadsLabel ? _kGap : _kTail,
        ),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        splashRadius: 18,
      ),
    );
  }
}
