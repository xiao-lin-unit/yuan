import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/state/app_config.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/feedback · 反馈族
/// 【实现功能】加载骨架；多行占位块，减少动效开启时自动短路为静态占位，不播放 shimmer。
/// 【使用限制】`reduceMotion` 从 AppConfig 读，组件不判断主题明暗；`lines` 上限由调用方控制，禁止固定高度包裹长文本。
/// 【入参与结果】`AppSkeleton({lines = 3, compact})` 返回 Widget，调用方放在 body 区域；无返回值以外的状态。
/// 【异常与调用方处理】不抛异常；AppConfig 未注入时 of() 回退默认（reduceMotion=false），调用方需自行在正式接入时注入实例以让系统「减少动效」生效。
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({super.key, this.lines = 3, this.compact = false});
  final int lines;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppConfig.of(context).reduceMotion;
    final scheme = AppColorSpec.global(context);
    final height = compact ? AppSpacingSpec.gapSm : AppSpacingSpec.gapMd;
    return Semantics(
      label: AppL10n.loading,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < lines; i++) ...[
              Container(
                height: height,
                width: i == lines - 1 ? AppSpacingSpec.gapSectionLoose : double.infinity,
                decoration: BoxDecoration(
                  color: reduceMotion
                      ? scheme.surfaceContainer
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceBadge),
                ),
              ),
              if (i != lines - 1) const SizedBox(height: AppSpacingSpec.gapXs),
            ],
          ],
        ),
      ),
    );
  }
}
