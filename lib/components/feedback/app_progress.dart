import 'package:material_ui/material_ui.dart';
import '../contracts/app_content_status.dart';
import '../crosscutting/app_l10n.dart';
import '../tokens/app_spacing.dart';

/// 【所属模块】components/feedback · 反馈族
/// 【实现功能】线性 / 圆形进度；`value` 为 null 时走不确定态，统一消费 AppContentStatus.loading 的展示语义。
/// 【使用限制】`value` 必须归一化到 0~1，由调用方自行 clamp；组件不持有进度值（受控）；文案走 AppL10n。
/// 【入参与结果】`AppProgress({value, circular, label})` 返回 Widget；`label` 为空时不渲染文字。
/// 【异常与调用方处理】不抛异常；传入越界 value 时由 Flutter 的 LinearProgressIndicator 自行处理，调用方需自行保证归一化。
class AppProgress extends StatelessWidget {
  const AppProgress({super.key, this.value, this.circular = false, this.label});
  final double? value;
  final bool circular;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final indicator = circular
        ? CircularProgressIndicator(value: value, color: scheme.primary)
        : LinearProgressIndicator(value: value, color: scheme.primary);
    return Semantics(
      label: label ?? AppL10n.progress,
      value: value == null ? null : '${((value!) * 100).round()}%',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          indicator,
          if (label != null) ...[
            const SizedBox(height: AppSpacing.s2),
            Text(label!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
