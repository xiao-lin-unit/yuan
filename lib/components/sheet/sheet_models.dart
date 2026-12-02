import 'package:material_ui/material_ui.dart';

/// Sheet 内容组件的**数据契约**。
///
/// 这些类只描述「要展示什么」，不含任何颜色、字号、圆角、间距；
/// 所有视觉表现由 `lib/styles/sheet_tokens.dart` 与 `parts/` 里的通用零件负责。
/// 业务层（DAO / Controller）只需构造这些对象，不需要 import 任何样式文件。

/// 概览指标卡：标签 + 数值 + 可选单位。
@immutable
class SheetMetric {
  const SheetMetric({
    required this.label,
    required this.value,
    this.unit,
  });

  final String label;
  final String value;
  final String? unit;
}

/// 趋势柱：标签 + 归一化数值（0..1）+ 是否高亮。
@immutable
class SheetTrendPoint {
  const SheetTrendPoint({
    required this.label,
    required this.value,
    this.highlighted = false,
  }) : assert(value >= 0 && value <= 1);

  final String label;
  final double value;
  final bool highlighted;
}

/// 单选列表项。
///
/// 两种 leading 形态二选一：
/// - [icon]：语义矢量图标，走全局图标表（排序方式、优先级等抽象选项）；
/// - [swatch]：选项的代表色，由通用零件画成色点（主题色、分类色等）。
///
/// [swatch] 是**数据**（这个选项代表什么颜色），不是样式值；
/// 色点的尺寸、描边、选中态仍全部由 `parts/sheet_selectors.dart`
/// 按全局令牌渲染，业务层不写 BoxDecoration。
@immutable
class SheetOption<T> {
  const SheetOption({
    required this.value,
    required this.label,
    this.icon,
    this.swatch,
  }) : assert(
          icon != null || swatch != null,
          'SheetOption 需要 icon 或 swatch 之一作为 leading',
        );

  final T value;
  final String label;
  final IconData? icon;
  final Color? swatch;
}

/// 分类网格项。图标色由 `AppColorSpec.fixedIcon` 按 IconData 稳定映射，
/// 业务层不传颜色，只传语义图标。
@immutable
class SheetCategory<T> {
  const SheetCategory({
    required this.value,
    required this.label,
    required this.icon,
  });

  final T value;
  final String label;
  final IconData icon;
}

/// 胶囊标签项。
@immutable
class SheetTag<T> {
  const SheetTag({
    required this.value,
    required this.label,
  });

  final T value;
  final String label;
}

/// 底栏文字动作（播放列表 / 定时关闭之类）。
///
/// 注：表单项的描述已统一迁到 `sheet_form_items.dart` 的 [SheetFormItem]
/// sealed 层级（label + 控件类型 + 配置），公共表单组件负责渲染与值收集。
/// 这里不再保留「表单行 / 开关行」两套独立 spec，避免同一职责两套契约。
@immutable
class SheetFooterAction {
  const SheetFooterAction({
    required this.label,
    this.onTap,
  });

  final String label;
  final VoidCallback? onTap;
}

/// 确认弹层的语义类型：决定图标徽章与危险按钮的取色。
enum SheetIntent { neutral, danger, warning, success }
