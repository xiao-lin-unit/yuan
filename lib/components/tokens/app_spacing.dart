/// 【所属模块】components/tokens · 设计令牌（间距）
/// 【实现功能】8 点网格 + 4px 半步的唯一间距源；含表单、卡片、列表、页面别名。
/// 【使用限制】组件内只允许 `AppSpacing.xxx`，禁止 7/13/18/28 等非网格值；同一组件内对称内边距不得混用两个刻度；字号缩放只影响文字不影响间距。
/// 【入参与结果】无入参，全部为 `static const double`；结果直接传给 EdgeInsets / SizedBox / Wrap 的 spacing，不得再乘系数。
/// 【异常与调用方处理】不抛异常；调用方需自行保证不把间距当控件高度用（控件高度取 AppMetrics.controlHeight）。
class AppSpacing {
  const AppSpacing._();
  static const double s0 = 0, s1 = 4, s2 = 8, s3 = 12, s4 = 16;
  static const double s5 = 20, s6 = 24, s8 = 32, s10 = 40;
  static const double s12 = 48, s16 = 64, s20 = 80, s24 = 96;

  static const double pageHorizontal = s4;
  static const double pageVertical = s4;
  static const double cardPaddingCompact = s3;
  static const double cardPadding = s4;
  static const double cardPaddingLoose = s6;
  static const double moduleGap = s4;
  static const double sectionGap = s6;

  static const double formGroupGapV = s6;
  static const double formFieldGapV = s3;
  static const double formFieldGapH = s2;
  static const double formSubGroupGapH = s6;
  static const double formLabelGap = s1;
  static const double formTextGapV = s1;
  static const double formItemGapV = s6;

  static const double listItemPaddingH = s4;
  static const double listItemPaddingV = s3;
  static const double iconTextGap = s1;
  static const double touchTarget = s12;
  static const double controlHeight = s12;
  static const double controlHeightCompact = s10;
}
