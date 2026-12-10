import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】搜索输入框：中性填充面 + 前导搜索图标 + 可选清除，固定 48dp 高，键盘动作统一 search。
/// 【使用限制】受控：controller 由调用方持有并 dispose；组件不持有关键字，onChanged 只转发；不画装饰线、不写彩色。
/// 【入参与结果】`AppSearchInput({controller, hint, onChanged, onClear})`；onClear 为空时不渲染清除按钮，调用方需自行判断关键字是否为空。
/// 【异常与调用方处理】不抛异常；controller 为 null 时由调用方保证（required）；onChanged 内异常自行处理。
class AppSearchInput extends StatelessWidget {
  const AppSearchInput({
    super.key,
    required this.controller,
    this.hint,
    this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.pageInset),
      child: Container(
        height: AppSpacingSpec.touchTarget,
        // 搜索框是输入框而非卡片/列表项：显式保留一道 0.5dp 发丝线，
        // 告诉用户「这里能填」。卡片与列表项已统一默认无描边。
        decoration: AppSurface.tile(
          context,
          radius: AppRadiusSpec.surfaceTile,
          border: true,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: Row(
          children: <Widget>[
            Icon(Icons.search, size: AppIconSize.md, color: cs.onSurfaceVariant),
            const SizedBox(width: AppSpacingSpec.gapXs),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  isCollapsed: true,
                  constraints: const BoxConstraints(),
                  contentPadding: EdgeInsets.zero,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ),
            if (onClear != null)
              Semantics(
                button: true,
                label: '清除搜索',
                child: GestureDetector(
                  onTap: onClear,
                  child: SizedBox(
                    width: AppSpacingSpec.touchTarget,
                    height: AppSpacingSpec.touchTarget,
                    child: Icon(Icons.close,
                        size: AppIconSize.sm, color: cs.onSurfaceVariant),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
