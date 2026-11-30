import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/tokens · 设计令牌（主题种子）
/// 【实现功能】8 个主题种子色的唯一定义处；新增第 9 个主题只加一行枚举，零改组件。
/// 【使用限制】本文件是颜色字面量白名单之一（仅 8 个）；其他任何组件文件禁止 `Color(0x...)` / `Colors.xxx`。
/// 【入参与结果】枚举值携带 `label`（中文名）与 `seed`（种子色）；`AppTheme.build(v, b)` 收这两个值，返回 ThemeData。
/// 【异常与调用方处理】不抛异常；调用方需自行保证持久化时按 `name` 存字符串，反序列化用 `AppThemeVariant.values.firstWhere(..., orElse: ...)` 兜底。
enum AppThemeVariant {
  brandBlue('品牌蓝', Color(0xFF1677FF)),
  cyan('极客青', Color(0xFF13C2C2)),
  green('森野绿', Color(0xFF00B42A)),
  gold('鎏金黄', Color(0xFFFAAD14)),
  orange('日暮橙', Color(0xFFFA8C16)),
  red('熔岩红', Color(0xFFF5222D)),
  purple('星云紫', Color(0xFF722ED1)),
  pink('樱花粉', Color(0xFFEB2F96));

  const AppThemeVariant(this.label, this.seed);
  final String label;
  final Color seed;
}
