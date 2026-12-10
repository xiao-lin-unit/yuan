part of '../az_sheets.dart';
Future<void> showAzDeleteSheet(
  BuildContext context, {
  required String name,
  required Future<void> Function() onDelete,
}) async {
  await AppSheetShell.show<void>(
      context,
      header: const SheetHeader(
        title: '删除记录',
        centered: true,
        leading: SheetCancelAction(),
      ),
      child: ConfirmSheetContent(
        title: '删除「$name」？',
        description: _kDeleteDesc,
        secondaryLabel: '取消',
        primaryLabel: '确认删除',
        icon: AppIcons.trash,
        intent: SheetIntent.danger,
        footnote: '删除后进入回收站，30 天内可恢复。',
        onPrimaryAsync: () async {
          await onDelete();
        },
      ),
  );
}
