part of '../accounts_screen.dart';
List<AppNoteItem> _reminderItems(List<RepaymentReminder> reminders) {
  return <AppNoteItem>[
    for (final RepaymentReminder r in reminders)
      AppNoteItem(
        r.daysLeft == 0
            ? '${r.cardName} · 今天'
            : '${r.cardName} · 还有 ${r.daysLeft} 天',
        '要还 ${MoneyFormat.yuan0(r.amount)}，'
            '将从「${r.sourceName}」扣款。',
      ),
  ];
}

/// 底部口径说明 → [AppNoteItem] 列表。
/// 原来三条都是「短标签 + ⓘ 点开弹框」，现在直接列说明文字，
/// 去掉装饰性图标与二次点击，一屏读完。
