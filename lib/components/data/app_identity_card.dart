import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/data/app_surface.dart';
import 'package:yuan/styles/spec/app_spec.dart';
/// 【所属模块】components/data · 业务展示族
/// 【实现功能】身份卡：头像位（Widget 由调用方给，组件不认识图片类型）+ 姓名 + 副标题 + 右侧动作。
/// 【使用限制】受控：头像与文案由调用方构造并传入；组件不读 Provider、不查库；avatar 为空时用姓名首字占位。
/// 【入参与结果】`AppIdentityCard({name, subtitle, avatar, actionLabel, onAction, trailing})`；onAction 为空时不渲染动作。
/// 【异常与调用方处理】不抛异常；onAction 内异常由调用方自行 try/catch；name 为空串时显示单个空格占位，调用方应自行避免。
class AppIdentityCard extends StatelessWidget {
  const AppIdentityCard({
    super.key,
    required this.name,
    this.subtitle,
    this.avatar,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String name;
  final String? subtitle;
  final Widget? avatar;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.pageInset),
      child: Container(
        width: double.infinity,
        decoration: AppSurface.card(context),
        padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
        child: Row(
          children: <Widget>[
            if (avatar != null)
              avatar!
            else
              CircleAvatar(
                radius: AppSpacingSpec.gapSection,
                backgroundColor: cs.primaryContainer,
                child: Text(
                  name.isEmpty ? ' ' : name.substring(0, 1),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: cs.onPrimaryContainer),
                ),
              ),
            const SizedBox(width: AppSpacingSpec.gapMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: AppSpacingSpec.gapXxs),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (actionLabel != null && onAction != null)
              Semantics(
                button: true,
                label: actionLabel!,
                child: SizedBox(
                  width: AppSpacingSpec.touchTarget,
                  height: AppSpacingSpec.touchTarget,
                  child: IconButton(
                    onPressed: onAction,
                    icon: const Icon(Icons.edit_outlined),
                    color: cs.onSurfaceVariant,
                    tooltip: actionLabel,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
