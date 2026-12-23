import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart'
    show AppIcons, AppSurface;
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/service/flow/flow_query_facade.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/utils/money_format.dart';

part 'flow_day_cards/flow_day_card.dart';
part 'flow_day_cards/flow_day_record_row.dart';
part 'flow_day_cards/flow_day_list.dart';

/// 日期标签：今天 / 昨天 / 前天 / MM.DD（与原型一致）。
/// 【所属模块】screens/entry/widgets · 日记录卡
/// 【实现功能】把日期转成卡片头文案，空日照样有标签。
/// 【使用限制】纯字符串派生，不读库；调用方传入的 date 已按自然日归零。
/// 【入参与结果】收 date；返回 String。
/// 【异常与调用方处理】不抛异常。
String flowDayLabel(DateTime date) {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int diff = today.difference(date).inDays;
  final String md =
      '${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  return switch (diff) {
    0 => '$md 今天',
    1 => '$md 昨天',
    2 => '$md 前天',
    _ => md,
  };
}
