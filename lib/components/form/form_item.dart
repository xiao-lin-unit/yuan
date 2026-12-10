import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/tokens/app_tokens.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/form · 表单字段外壳
/// 【实现功能】统一渲染 label、必填星、控件、错误文案与帮助文案；错误态用 Semantics(liveRegion:true) 朗读。
/// 【使用限制】所有非 hasOwnLabel 字段由 AppForm 自动包裹；自身不带 margin，字段间距由布局容器统一提供；禁止在外壳内再套一层 label。
/// 【入参与结果】`FormItem({required label, required required, errorText, required child, helper})`；errorText 优先于 helper，二者互斥。
/// 【异常与调用方处理】不抛异常；调用方需自行保证 errorText 已翻译（走 AppL10n），外壳不负责文案转换。
class FormItem extends StatelessWidget {
  const FormItem({
    super.key,
    required this.label,
    required this.required,
    required this.errorText,
    required this.child,
    this.helper,
  });
  final String label;
  final bool required;
  final String? errorText;
  final Widget child;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final scheme = AppColorSpec.global(context);
    return Semantics(
      liveRegion: errorText != null,
      label: errorText == null ? null : '$label：$errorText',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: tokens.labelStyle),
              if (required) ...[
                const SizedBox(width: AppSpacingSpec.formLabelGap),
                Text('*', style: TextStyle(color: scheme.error)),
              ],
            ],
          ),
          const SizedBox(height: AppSpacingSpec.formLabelGap),
          child,
          if (errorText != null || helper != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacingSpec.formTextGapV),
              child: Text(
                errorText ?? helper!,
                style: errorText != null ? tokens.errorStyle : tokens.helperStyle,
              ),
            ),
        ],
      ),
    );
  }
}
