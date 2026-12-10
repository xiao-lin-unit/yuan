import 'package:material_ui/material_ui.dart';

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/components/components.dart' as kit;

import 'package:yuan/styles/app_fixed_colors.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 账户形态 → 语义图标。放在业务模块内（不是全局图标表），
/// 因为只有账户列表/明细用得到，且要认识 AccountType 这个业务枚举。
IconData accountTypeIcon(AccountType type) => switch (type) {
      AccountType.bank => AppIcons.accountBank,
      AccountType.cash => AppIcons.accountCash,
      AccountType.wechat => AppIcons.accountWechat,
      AccountType.alipay => AppIcons.accountAlipay,
      AccountType.creditCard => AppIcons.accountCreditCard,
      // 花呗 / 借呗暂复用现有矢量图标，不新增图标资产；
      // 两者都是信用类形态，等负债模块联动再考虑专属图标。
      AccountType.huabei => AppIcons.accountAlipay,
      AccountType.jiebei => AppIcons.accountCreditCard,
      AccountType.socialSecurity => AppIcons.accountSocial,
      AccountType.housingFund => AppIcons.accountHousing,
      AccountType.giftCard => AppIcons.accountGiftCard,
      AccountType.frozen => AppIcons.accountFrozen,
      // 契-14：K4 投资账户唯一形态，图标走已有的 investment 矢量，
      // 不新增图标资产。穷尽 switch 必须列出，否则加形态就编译不过。
      AccountType.stockAccount => AppIcons.investment,
      AccountType.other => AppIcons.accountOther,
    };

/// 账户行：用组件库 [kit.AppRowTile] 重做，去掉彩色渐变徽章与
/// 装饰性描边，改为中性圆形图标底 + 发丝线卡面。
///
/// 【拖柄是可选参数，不是第二种渲染模式】[dragIndex] 为 null 时不渲染
/// 左侧手柄，其余布局逐像素不变；传值时给当前列表内的下标，由
/// [ReorderableDragStartListener] 交给外层 ReorderableListView。
/// 业务逻辑（图标映射、金额口径、还款日徽章）一行未改。
class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.account,
    required this.index,
    required this.onTap,
    this.dragIndex,
  });

  final AccountRecord account;
  final int index;
  final VoidCallback onTap;
  final int? dragIndex;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = AppColorSpec.global(context);
    final bool credit = account.kind == AccountKind.credit;
    final bool locked = account.kind == AccountKind.restricted;
    // 账户形态图标走固定彩色：同一形态永远同色，换主题 / 切深色不变。
    final IconData typeIcon = accountTypeIcon(account.type);
    final FixedIconPalette fixed = AppFixedColors.forIcon(typeIcon);

    return kit.AppRowTile(
      title: account.name,
      subtitle: locked ? '受限 · ${account.subtitle}' : account.subtitle,
      leading: Container(
        width: AppSpacingSpec.gapPageBottom,
        height: AppSpacingSpec.gapPageBottom,
        decoration: BoxDecoration(
          color: fixed.background,
          borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
        ),
        child: kit.AppIcon(
          typeIcon,
          size: kit.AppIconSize.md,
          color: fixed.foreground,
        ),
      ),
      trailing: Text(
        credit
            ? '可用额度 ${MoneyFormat.orDash(account.availableCredit)}'
            : MoneyFormat.yuan0(account.balance),
      ),
      tone: credit ? cs.error : null,
      badge: credit && account.dueDay != null
          ? kit.AppValueBadge(
              '还款日每月 ${account.dueDay} 日',
              color: cs.error,
            )
          : null,
      dragIndex: dragIndex,
      onTap: onTap,
    );
  }
}
