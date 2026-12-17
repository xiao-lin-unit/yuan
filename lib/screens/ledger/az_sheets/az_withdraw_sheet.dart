part of '../az_sheets.dart';

/// 撤回最后一次还款的二次确认：说清「留痕 + 回溯」，不做金额输入。
/// 【所属模块】screens/ledger · 还款撤回弹层
/// 【实现功能】带出最后一笔还款的期号、实还金额与还款日，确认后调 onWithdraw；取消不写库。
/// 【使用限制】只展示共享账本已给的信息，不读库、不判规则；文案走简洁口径；金额与期号由调用方传入。
/// 【入参与结果】收 context / 名称 / 实还金额 / 还款时间毫秒 / 期号 / 撤回回调；返回 `Future<void>`，调用方必须判 mounted。
/// 【异常与调用方处理】不吞异常；onWithdraw 的写库异常原样上抛，由调用方 try/catch 提示「撤回未生效」。
Future<void> showAzWithdrawSheet(
  BuildContext context, {
  required String name,
  required double amount,
  required int repaidAt,
  required int termNo,
  required Future<void> Function() onWithdraw,
}) async {
  final DateTime at = DateTime.fromMillisecondsSinceEpoch(repaidAt);
  final String when = repaidAt > 0
      ? '${at.year}-${at.month.toString().padLeft(2, '0')}-'
          '${at.day.toString().padLeft(2, '0')}'
      : '';
  final String what = (termNo > 0
          ? '第 $termNo 期 · 实还 ${MoneyFormat.yuan(amount)}'
          : '提前还款 · 实还 ${MoneyFormat.yuan(amount)}') +
      (when.isEmpty ? '' : ' · $when');
  await AppSheetShell.show<void>(
    context,
    header: const SheetHeader(
      title: '撤回最后一次还款',
      centered: true,
      leading: SheetCancelAction(),
    ),
    child: ConfirmSheetContent(
      title: '撤回「$name」的 $what？',
      description: '这笔还款记录会标成「已撤回」保留，不删除；贷款剩余本金、'
          '已还期数、总亏损、当前待还计划与账户余额都回到这次还款之前。'
          '只撤最后一次，可再次撤回更早的一笔。',
      secondaryLabel: '取消',
      primaryLabel: '确认撤回',
      icon: AppIcons.refresh,
      intent: SheetIntent.warning,
      footnote: '不会改写当时的金额，也不会删除任何账户流水。',
      onPrimaryAsync: () async {
        await onWithdraw();
      },
    ),
  );
}
