import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'package:yuan/components/contracts/app_date_time.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/fields/configs.dart';

/// 【所属模块】components/fields · 字段控件
/// 【实现功能】日期 / 时间 / 日期时间统一入口，mode 取代 4 个独立组件；格式化走 intl，主题由系统选择器 builder 注入当前 ThemeData。
/// 【使用限制】`firstDate / lastDate` 边界统一由配置给，各 mode 不各写一套格式化；区间值用 AppDateRange（本并存实现先支持单值，区间在 config.mode=range 时由调用方自行构造）。
/// 【入参与结果】`AppDatePicker({required config, required ctx})`；点击弹系统选择器，`ctx.onChanged` 回写 DateTime（time 模式回写 TimeOfDay 由调用方转换）；返回 Widget。
/// 【异常与调用方处理】`DateFormat` 解析非法 format 会抛 FormatException 并由 Flutter 显示错误，调用方需自行保证 format 合法；showDatePicker 的 context 无效时抛异常，调用方需自行 try/catch。
class AppDatePicker extends StatelessWidget {
  const AppDatePicker({super.key, required this.config, required this.ctx});
  final DateFieldConfig config;
  final FieldContext ctx;

  String _format(DateTime? v) =>
      v == null ? '' : DateFormat(config.format).format(v);

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final first = config.firstDate ?? DateTime(now.year - 100);
    final last = config.lastDate ?? DateTime(now.year + 20);
    final theme = Theme.of(context);
    DateTime? result;
    if (config.mode == AppDateMode.time) {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(ctx.value as DateTime? ?? now),
        builder: (c, child) => Theme(data: theme, child: child ?? const SizedBox.shrink()),
      );
      if (t != null) {
        final base = ctx.value as DateTime? ?? now;
        result = DateTime(base.year, base.month, base.day, t.hour, t.minute);
      }
    } else {
      result = await showDatePicker(
        context: context,
        initialDate: ctx.value as DateTime? ?? now,
        firstDate: first,
        lastDate: last,
        builder: (c, child) => Theme(data: theme, child: child ?? const SizedBox.shrink()),
      );
    }
    if (result != null) ctx.onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final text = _format(ctx.value as DateTime?);
    return Semantics(
      button: true,
      enabled: ctx.enabled,
      label: '${config.label}：$text',
      child: InkWell(
        onTap: ctx.enabled ? () => _pick(context) : null,
        child: InputDecorator(
          decoration: fieldDecoration(
            ctx,
            hint: config.hint,
            suffixIcon: const Icon(Icons.calendar_today_outlined),
          ),
          child: Text(text.isEmpty ? (config.hint ?? '') : text),
        ),
      ),
    );
  }
}
