import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/layout · 布局族
/// 【实现功能】间距容器；`compact: true` 等价于 Space.Compact（子项间距归零），普通态用 8 点网格统一间隔。
/// 【使用限制】`spacing` / `runSpacing` 只收 AppSpacing 刻度；`compact=true` 时忽略 spacing；同体变体不另起组件名。
/// 【入参与结果】`AppSpace({children, axis, spacing, runSpacing, compact})` 返回 Widget；axis 默认 horizontal。
/// 【异常与调用方处理】不抛异常；children 为空时返回 SizedBox.shrink，调用方无需额外判空。
class AppSpace extends StatelessWidget {
  const AppSpace({
    super.key,
    this.children = const [],
    this.axis = Axis.horizontal,
    this.spacing = AppSpacingSpec.gapXs,
    this.runSpacing = AppSpacingSpec.gapSm,
    this.compact = false,
  });
  final List<Widget> children;
  final Axis axis;
  final double spacing;
  final double runSpacing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final gap = compact ? AppSpacingSpec.gapNone : spacing;
    if (axis == Axis.horizontal && children.length > 1) {
      return Wrap(spacing: gap, runSpacing: runSpacing, children: children);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: gap, height: axis == Axis.vertical ? gap : 0),
          children[i],
        ],
      ],
    );
  }
}
