import 'package:material_ui/material_ui.dart';

import 'package:yuan/styles/spec/app_color_spec.dart';

/// 表单必填标记：紧跟在 label 之后的红色 `*`。
///
/// 独立零件的意义：需要标注的字段挂上它，不需要时整行删掉即可；
/// 颜色 / 字号都不由业务层决定，也不再把 `*` 拼进 label 字符串
/// （那样星号会继承 label 的灰字色，看起来不明显）。
/// 【所属模块】components/data · 表单零件
/// 【实现功能】渲染单个红色星号；颜色取 `AppColorSpec.component(context).requiredMark`
///   （M3 `cs.error`，不随主题种子变），字号沿用传入的 label 样式，不另造字阶。
/// 【使用限制】只挂在 label 之后；不需要标注时不要渲染本组件。表单项统一走
///   `SheetFormItem.isRequired`，业务层不得把 `*` 写进 label 文本。
/// 【入参与结果】[style] 选填（传当前 label 的 TextStyle）；build 返回单个 Text。
/// 【异常与调用方处理】不抛异常；在 MaterialApp 之下即可拿到有效 ColorScheme。
class AppRequiredMark extends StatelessWidget {
  const AppRequiredMark({super.key, this.style});

  /// 沿用 label 的字号 / 字重，组件只覆盖颜色。
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColorSpec.component(context).requiredMark;
    final TextStyle base = style ??
        Theme.of(context).textTheme.labelMedium ??
        const TextStyle();
    return Text('*', style: base.copyWith(color: color));
  }
}
