part of '../account_sheets.dart';
Future<void> showAccountBindingsSheet(
  BuildContext context, {
  required AccountController catalog,
  required SavingsAccountController savings,
  required AccountRecord account,
}) async {
  // 社保账户基本无法支取（3.5），不允许打开这个编辑器。
  // 详情页已经不显示入口，这里是第二层防御；Controller.setBindings
  // 还有第三层硬校验，三层都不写无效绑定。
  if (account.type == AccountType.socialSecurity) {
    throw StateError('社保账户不能绑定支出类型');
  }
  final List<CategoryPick<Object>> picks = expenseCategoryPicks(context);
  final Set<Object> initial =
      Set<Object>.from(catalog.bindingsOf(account.id!));
  // 与「新增账户」的绑定字段共用同一个类型选择组件：不再把全部分类
  // 平铺成一列标签，点选在 4 列图标网格里完成，取消不改库。
  // 绑定是**多选**，显式传 mode，避免组件默认口径将来变化时踩空。
  final Set<Object>? result = await CategoryPickerSheetContent.show<Object>(
    context,
    items: picks,
    initialSelected: initial,
    mode: CategoryPickMode.multiple,
    title: '可支付支出类型',
  );
  if (result == null) return;
  await savings.setBindings(account.id!, result.whereType<int>().toSet());
}

/// ③ 归档 / 恢复账户（3.7）。写库成功才关弹层。
/// 只改标记、不写流水，属共享账本的通用记录维护。
Future<void> showAccountArchiveSheet(
  BuildContext context, {
  required AccountController catalog,
  required AccountRecord account,
  required bool archive,
}) async {
  await AppSheetShell.show<void>(
    context,
    header: SheetHeader(
      title: archive ? '归档账户' : '恢复账户',
      centered: true,
      leading: const SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title:
          archive ? '确认归档「${account.name}」？' : '确认恢复「${account.name}」？',
      description: archive
          ? '归档后该账户不再显示于日常列表，历史流水完整保留，可随时恢复。'
          : '恢复后该账户将重新显示于账户页，历史流水保持不变。',
      secondaryLabel: '取消',
      primaryLabel: archive ? '确认归档' : '确认恢复',
      icon: archive ? AppIcons.archive : AppIcons.unarchive,
      intent: SheetIntent.warning,
      footnote: '该操作可随时撤销。',
      onPrimaryAsync: () => catalog.setArchived(account.id!, archive),
    ),
  );
}

/// ③ 删除账户（3.8 先数流水再提示；10.7 进回收站 30 天）。
Future<void> showAccountDeleteSheet(
  BuildContext context, {
  required AccountController catalog,
  required AccountRecord account,
}) async {
  final int entries = await catalog.countEntries(account.id!);
  if (!context.mounted) return;
  await AppSheetShell.show<void>(
    context,
    header: SheetHeader(
      title: '删除账户',
      centered: true,
      leading: const SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title: '删除「${account.name}」？',
      description: '该账户下共有 $entries 笔记录。删除后记录仍将保留，'
          '但不再关联该账户。',
      secondaryLabel: '取消',
      primaryLabel: '确认删除',
      icon: AppIcons.trash,
      intent: SheetIntent.danger,
      footnote: '删除后将进入回收站，30 天内可恢复。',
      onPrimaryAsync: () => catalog.delete(account.id!),
    ),
  );
}

// ══════════════════════════════════════════════════════════════════
// 提交逻辑：储蓄类与信用卡**分开**，两条路径不共用任何实现
// ══════════════════════════════════════════════════════════════════

/// 表单值 → 两个业务处理器之一。工作逻辑：按 key 取值 → 按类别分派 →
/// `await 处理器.save` → 成功才由公共组件关闭弹层；抛异常则提示且保持打开。