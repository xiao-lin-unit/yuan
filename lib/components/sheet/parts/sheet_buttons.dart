import 'package:material_ui/material_ui.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

// ── 组件私有常量（只服务本文件）────────────────────────────────
const double _kLoadingSize = 20;
const double _kLoadingStroke = 2;

/// A 标准主操作按钮：**实心 role 色 + 10px 圆角 + 无渐变 + 无光晕**。
///
/// [danger] = true 时切成语义「支出」红实底（删除确认）。
/// [loading] = true 时显示进度圈并禁用点击，配合 `await` 保存链路。
/// 类名与构造参数一个未改，调用方零改动；渐变 getter 仍留在
/// [SheetPalette] 里，想回退旧观感只需把本文件改回去。
class SheetGradientButton extends StatelessWidget {
  const SheetGradientButton({
    super.key,
    required this.label,
    this.onPressed,
    this.danger = false,
    this.loading = false,
    this.icon,
    this.height = AppSheetSize.primaryButtonHeight,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool loading;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final text = SheetText.of(context);
    final cs = AppColorSpec.global(context);
    final enabled = onPressed != null && !loading;
    final activeVisual = onPressed != null;

    // A 标准：实心色，不再消费 SheetPalette 的渐变 / 光晕。
    final Color background =
        danger ? p.tokens.expense : cs.primary;
    final Color foreground =
        danger ? p.onDangerGradient : p.onPrimaryGradient;

    final Widget content = loading
        ? SizedBox(
            width: _kLoadingSize,
            height: _kLoadingSize,
            child: CircularProgressIndicator(
              strokeWidth: _kLoadingStroke,
              color: foreground,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: AppIconSize.medium, color: foreground),
                const SizedBox(width: AppSpacingSpec.gapXs),
              ],
              Text(
                label,
                style: text.buttonLabel.copyWith(color: foreground),
              ),
            ],
          );

    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: activeVisual ? background : p.unselectedTint,
        borderRadius: BorderRadius.circular(AppRadiusSpec.small),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadiusSpec.small),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadiusSpec.small),
          onTap: enabled ? onPressed : null,
          child: Center(
            child: (loading || enabled)
                ? content
                : Text(
                    label,
                    style: text.plainButtonLabel.copyWith(
                      color: p.mutedText,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 次要按钮：中性底 + 1dp 发丝线 + 10px 圆角（「再想想」）。
class SheetPlainButton extends StatelessWidget {
  const SheetPlainButton({
    super.key,
    required this.label,
    this.onPressed,
    this.height = AppSheetSize.secondaryButtonHeight,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.unselectedTint,
        borderRadius: BorderRadius.circular(AppRadiusSpec.small),
        border: AppBorderSpec.schemeOutlineOf(AppColorSpec.global(context)),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadiusSpec.small),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadiusSpec.small),
          onTap: onPressed,
          child: Center(
            child: Text(
              label,
              style: SheetText.of(context).plainButtonLabel,
            ),
          ),
        ),
      ),
    );
  }
}

/// 两个等宽按钮并排（确认弹层的「再想想 / 确认删除」）。
class SheetButtonPair extends StatelessWidget {
  const SheetButtonPair({
    super.key,
    required this.secondaryLabel,
    required this.primaryLabel,
    this.onSecondary,
    this.onPrimary,
    this.danger = false,
    this.loading = false,
  });

  final String secondaryLabel;
  final String primaryLabel;
  final VoidCallback? onSecondary;
  final VoidCallback? onPrimary;
  final bool danger;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: SheetPlainButton(
            label: secondaryLabel,
            onPressed: loading ? null : onSecondary,
          ),
        ),
        const SizedBox(width: AppSheetSize.itemGap),
        Expanded(
          child: SheetGradientButton(
            label: primaryLabel,
            onPressed: onPrimary,
            danger: danger,
            loading: loading,
          ),
        ),
      ],
    );
  }
}
