import 'package:material_ui/material_ui.dart';

/// 【所属模块】components/contracts · 统一契约（日期族）
/// 【实现功能】AppDatePicker / AppTimeSelect / AppCalendar 共用 value 类型、边界、语言、格式化与主题注入规格。
/// 【使用限制】区间值必须是 AppDateRange；`onChanged` 必填且一律受控；`themeBuilder` 由调用方注入当前 ThemeData，避免系统选择器白屏。
/// 【入参与结果】`AppDateTimeSpec({mode, value, range, required onChanged, ...})`；`value` 为 DateTime 或 AppDateRange；`AppDateRange.duration` 返回 Duration。
/// 【异常与调用方处理】不抛异常；`firstDate > lastDate` 与区间倒置由调用方自行在传给系统选择器前校验，契约不拦截。
enum AppDateMode { date, time, dateTime, month, week, range }

@immutable
class AppDateRange {
  const AppDateRange(this.start, this.end);
  final DateTime start, end;
  Duration get duration => end.difference(start);
}

@immutable
class AppDateTimeSpec {
  const AppDateTimeSpec({
    this.mode = AppDateMode.date,
    this.value,
    this.range,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.locale,
    this.format = 'yyyy-MM-dd',
    this.use24Hour = true,
    this.themeBuilder,
  });
  final AppDateMode mode;
  final Object? value;
  final AppDateRange? range;
  final ValueChanged<Object?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final Locale? locale;
  final String format;
  final bool use24Hour;
  final Widget Function(BuildContext, Widget?)? themeBuilder;
}
