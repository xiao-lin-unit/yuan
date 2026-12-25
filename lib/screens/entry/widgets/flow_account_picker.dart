import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart'
    show
        AppIcons,
        AppSheetShell,
        SheetActions,
        SheetHeader,
        SheetSectionLabel;
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/screens/accounts/widgets/account_card.dart'
    show accountTypeIcon;
import 'package:yuan/styles/app_fixed_colors.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/utils/money_format.dart';

/// 「选择一个账户」：按账户类别分组的图标 + 名称网格，不是下拉选择。
///
/// 【所属模块】screens/entry · 账户选择弹层
/// 【实现功能】候选由调用方按业务过滤好传入；按 [AccountKind.groupOrder]
///   （账户页同一分区顺序）分组，每组 5 列图标格，格内显示名称与当前余额；
///   另有「不选择账户」一格；点选即关并回传账户 id，null 表示不选。
/// 【使用限制】复用的全是抽象公共组件与既有图标真源 [accountTypeIcon]；
///   不读 Controller、不写库、不按支出/收入切形态；不套第二层外壳、不用对话框列表。
/// 【入参与结果】[showFlowAccountPicker] 收 context / accounts / selected，
///   返回 `Future<int?>`（null = 不选或点外部关闭）。
/// 【异常与调用方处理】不抛异常；空候选由调用方先提示，本组件只渲染空态文案。
Future<int?> showFlowAccountPicker(
  BuildContext context, {
  required List<AccountRecord> accounts,
  required int? selected,
}) async =>
    AppSheetShell.show<int>(
      context,
      header: const SheetHeader(title: '选择一个账户'),
      child: FlowAccountPickerContent(
        accounts: accounts,
        selected: selected,
      ),
    );

/// 弹层内容：纯 Column，不套外壳、不直接 Navigator.pop。
class FlowAccountPickerContent extends StatelessWidget {
  const FlowAccountPickerContent({
    super.key,
    required this.accounts,
    required this.selected,
  });

  final List<AccountRecord> accounts;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    // 分组顺序与账户页一致，不另造一套排序规则；空组不渲染标题。
    final List<AccountKind> kinds = AccountKind.values.toList(growable: false)
      ..sort((AccountKind a, AccountKind b) => a.groupOrder.compareTo(b.groupOrder));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: AppSpacingSpec.gapSm),
        // 不选择账户：与下面网格同一格语言，点选即关、回传 null。
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: Wrap(
            spacing: AppSpacingSpec.gapSm,
            runSpacing: AppSpacingSpec.gapSm,
            children: <Widget>[
              SizedBox(
                width: AppSpacingSpec.gapSectionLoose,
                child: _AccountTile(
                  label: '不选择账户',
                  detail: null,
                  icon: AppIcons.block,
                  palette: AppFixedColors.byKey('account'),
                  selected: selected == null && accounts.isNotEmpty,
                  onTap: () => SheetActions.close<int>(context, null),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacingSpec.gapSm),
        Divider(height: 1, color: cs.outlineVariant),
        if (accounts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
            child: Text('暂无可选账户，请先到「账户」页新建。',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant)),
          )
        else
          for (final AccountKind kind in kinds) ...<Widget>[
            if (accounts.any((AccountRecord a) => a.kind == kind)) ...<Widget>[
              SheetSectionLabel(label: kind.label),
              const SizedBox(height: AppSpacingSpec.gapSm),
              _AccountGrid(
                accounts: accounts
                    .where((AccountRecord a) => a.kind == kind)
                    .toList(growable: false),
                selected: selected,
              ),
              const SizedBox(height: AppSpacingSpec.gapMd),
            ],
          ],
      ],
    );
  }
}

/// 5 列账户网格：与分类网格同构（图标 + 名称），额外带一行余额。
class _AccountGrid extends StatelessWidget {
  const _AccountGrid({required this.accounts, required this.selected});

  final List<AccountRecord> accounts;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    const int columns = 5;
    const double gap = AppSpacingSpec.gapSm;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double tile = constraints.hasBoundedWidth
              ? (constraints.maxWidth - (columns - 1) * gap) / columns
              : AppSpacingSpec.gapSectionLoose;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: <Widget>[
              for (final AccountRecord a in accounts)
                SizedBox(
                  width: tile,
                  child: _AccountTile(
                    label: a.name,
                    detail: MoneyFormat.yuan(a.balance),
                    icon: accountTypeIcon(a.type),
                    palette: AppFixedColors.forIcon(
                      accountTypeIcon(a.type),
                      key: a.name,
                    ),
                    selected: a.id != null && a.id == selected,
                    onTap: () => SheetActions.close<int>(context, a.id),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.label,
    required this.detail,
    required this.icon,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? detail;
  final IconData icon;
  final FixedIconPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceCard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: AppSpacingSpec.gapPageBottom,
            height: AppSpacingSpec.gapPageBottom,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.background,
              border: selected
                  ? Border.all(color: cs.primary, width: AppBorderSpec.hairline)
                  : null,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: AppIconSize.lg, color: palette.foreground),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected ? cs.primary : cs.onSurface,
            ),
          ),
          if (detail != null)
            Text(
              detail!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: cs.onSurfaceVariant, fontSize: 10),
            ),
        ],
      ),
    );
  }
}
