part of '../account_sheets.dart';
Future<AccountKind?> showAccountKindPicker(BuildContext context) =>
    AppSheetShell.show<AccountKind>(
      context,
      header: const SheetHeader(
        title: '新增账户',
        subtitle: '请选择账户类别',
        centered: true,
        leading: SheetCloseButton(),
      ),
      child: CategorySheetContent<AccountKind>(
        categories: <SheetCategory<AccountKind>>[
          SheetCategory<AccountKind>(
            value: AccountKind.liquid,
            label: AccountKind.liquid.label,
            icon: AppIcons.accountBank,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.credit,
            label: AccountKind.credit.label,
            icon: AppIcons.accountCreditCard,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.restricted,
            label: AccountKind.restricted.label,
            icon: AppIcons.locked,
          ),
          SheetCategory<AccountKind>(
            value: AccountKind.investment,
            label: AccountKind.investment.label,
            icon: AppIcons.accountCash,
          ),
        ],
        allLabel: '全部类型',
      ),
    );

/// ① 新增 / 编辑账户。**同一个 FormSheetContent**，但表单项与提交
/// 处理器按 [kind] 分开：储蓄类走 [savings]，信用卡走 [credit]。