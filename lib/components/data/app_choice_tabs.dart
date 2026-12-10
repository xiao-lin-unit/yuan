import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】分段选择：受控泛型 Tabs，选中态用 primaryContainer 而非彩色渐变，48dp 高。
/// 【使用限制】受控：selected 与 onChanged 必须由调用方持有；组件内不保存选中值；options 至少 2 项由调用方保证。
/// 【入参与结果】`AppChoiceOption<T>(value, label)`；`AppChoiceTabs<T>({options, selected, onChanged})` 返回 Widget，onChanged 回调 T。
/// 【异常与调用方处理】不抛异常；selected 不在 options 里时全部按未选中渲染，调用方需自行保证数据一致。
class AppChoiceOption<T> {
  const AppChoiceOption(this.value, this.label);
  final T value;
  final String label;
}

class AppChoiceTabs<T> extends StatelessWidget {
  const AppChoiceTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<AppChoiceOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.pageInset),
      child: Container(
        decoration: AppSurface.badge(context),
        padding: const EdgeInsets.all(AppSpacingSpec.gapXxs),
        child: Row(
          children: <Widget>[
            for (final AppChoiceOption<T> o in options)
              Expanded(
                child: Semantics(
                  selected: o.value == selected,
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(o.value),
                    child: Container(
                      height: AppSpacingSpec.controlHeightCompact,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: o.value == selected ? cs.primaryContainer : null,
                        borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceBadge),
                      ),
                      child: Text(
                        o.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: o.value == selected
                              ? cs.onPrimaryContainer
                              : cs.onSurfaceVariant,
                          fontWeight: o.value == selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
