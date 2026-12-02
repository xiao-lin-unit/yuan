import 'package:material_ui/material_ui.dart';

/// 一组固定彩色图标色对：饱和前景 + 浅色底。
///
/// 与 `AppIconTone` 的区别：这里**不读** `ColorScheme` / `Theme` / seed /
/// brightness，全部是写死的 hex。换主题、切深色、调对比度都不会变，
/// 满足「图标使用固定彩色，不再跟随系统颜色」。
class FixedIconPalette {
  const FixedIconPalette(this.foreground, this.background);

  /// 图标本体色（饱和、实色）。
  final Color foreground;

  /// 图标底板色（同色相的浅色，约为 10%~15% 明度）。
  final Color background;
}

/// 【所属模块】styles · 固定彩色图标色表
/// 【实现功能】给图标徽章 / 账户形态图标 / 功能入口提供**不随主题变化**的固定色对，按语义 key 或 IconData 码点稳定映射。
/// 【使用限制】只允许图标类控件消费；不得用于金额、状态语义（收入绿/支出红）或大面积表面；新增色对必须同时给 foreground 与 background，且两者 contrast ≥ 4.5:1。
/// 【入参与结果】`forIcon(icon, {key, index})` / `byKey(key)` 返回 [FixedIconPalette]；`palette` 为 10 组常量色对，index 与码点取模后恒定。
/// 【异常与调用方处理】不抛异常；`key` 为 null 时自动回退到码点映射，调用方无需处理空值；若需要「同一图标在不同位置不同色」请显式传不同 `index`，不要改本表。
abstract final class AppFixedColors {
  /// 第一组即参考图：玫红实心图标 + 浅粉圆角底。
  static const List<FixedIconPalette> palette = <FixedIconPalette>[
    FixedIconPalette(Color(0xFFE8455F), Color(0xFFFDE8ED)), // 玫红 / 浅粉
    FixedIconPalette(Color(0xFF2F7DE1), Color(0xFFE6F0FF)), // 蓝 / 浅蓝
    FixedIconPalette(Color(0xFF1E9E78), Color(0xFFE1F5EE)), // 青绿 / 浅绿
    FixedIconPalette(Color(0xFFE08A24), Color(0xFFFFF0DE)), // 琥珀 / 浅橙
    FixedIconPalette(Color(0xFF7A56D6), Color(0xFFF0EAFF)), // 紫 / 浅紫
    FixedIconPalette(Color(0xFF0E9AA7), Color(0xFFE0F6F8)), // 青 / 浅青
    FixedIconPalette(Color(0xFFD0527A), Color(0xFFFCE9F1)), // 品红 / 浅玫
    FixedIconPalette(Color(0xFF4B7A2B), Color(0xFFEDF6E4)), // 草绿 / 浅草
    FixedIconPalette(Color(0xFFC05A1E), Color(0xFFFFEBE0)), // 赭 / 浅赭
    FixedIconPalette(Color(0xFF4A5FC1), Color(0xFFE9ECFF)), // 靛 / 浅靛
  ];

  /// 语义 key → 固定色对。与主题解耦：回收站永远是玫红，分类永远是草绿。
  static FixedIconPalette byKey(String? key) => switch (key) {
        'trash' || 'delete' || 'expense' => palette[0],
        'knowledge' || 'about' || 'export' => palette[1],
        'category' || 'income' || 'success' => palette[7],
        'appearance' || 'warning' => palette[3],
        'manage' || 'color' || 'function' => palette[4],
        'import' || 'asset' => palette[2],
        'analysis' || 'chart' => palette[5],
        'profile' || 'user' => palette[6],
        'ledger' || 'debt' => palette[8],
        'accounts' || 'account' || 'wallet' => palette[0],
        _ => palette[1],
      };

  /// 稳定映射：同一个 [IconData] 永远拿到同一组色，不受主题 / 明暗 / 序号影响。
  /// [key] 优先；都没给时按码点取模，保证列表重排后颜色不跳。
  static FixedIconPalette forIcon(
    IconData icon, {
    String? key,
    int index = 0,
  }) {
    if (key != null && key.isNotEmpty) return byKey(key);
    final int code = icon.codePoint;
    final int n = palette.length;
    return palette[((code + index) % n + n) % n];
  }

  /// 仅取前景（不加底板的场景，例如横排功能入口的细线性图标）。
  static Color foregroundFor(IconData icon, {String? key, int index = 0}) =>
      forIcon(icon, key: key, index: index).foreground;
}
