import 'package:material_ui/material_ui.dart';

import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart';

/// 记账页底部的金额键盘（抽象公共组件，不认识「支出 / 收入 / 分类」）。
///
/// 4×4 按键：1~9、AC、0、`.`、×（退一位）、`+`、`-`、保存。
/// `+` / `-` 只做左结合的简单加减，不支持乘除与括号；这是「本次金额」
/// 的快捷累加，不是计算器，按键表里也就没有乘除键。
///
/// 【所属模块】components/function · 金额键盘
/// 【实现功能】把按键转成表达式字符串上抛，并提供与按键表同源的求值函数。
/// 【使用限制】纯受控组件，自己不持有表达式；不读库、不校验业务必填、不格式化币种；
///   表达式只允许数字、`.`、`+`、`-`；求值结果可能为负，由调用方决定如何提示。
/// 【入参与结果】构造收 expression / onChanged / onSubmit；onSubmit 回传 [evaluate] 的结果（元）。
/// 【异常与调用方处理】不抛异常；空表达式求值为 0；不合法片段按 0 忽略，调用方需自行判 >0。
class AppAmountKeypad extends StatelessWidget {
  const AppAmountKeypad({
    super.key,
    required this.expression,
    required this.onChanged,
    required this.onSubmit,
  });

  /// 当前表达式，如 `'12.5+3'`；由页面持有，键盘只回写新值。
  final String expression;
  final ValueChanged<String> onChanged;
  final ValueChanged<double> onSubmit;

  /// 表达式求值：按 `+` / `-` 分段左结合累加，尾部运算符忽略。
  /// 与 [_press] 的按键约束同源，不引入第二套解析规则。
  static double evaluate(String expression) {
    double total = 0;
    int sign = 1;
    String buffer = '';
    void flush() {
      if (buffer.isNotEmpty) {
        total += sign * (double.tryParse(buffer) ?? 0);
        buffer = '';
      }
    }

    for (int i = 0; i < expression.length; i++) {
      final String c = expression[i];
      if (c == '+') {
        flush();
        sign = 1;
      } else if (c == '-') {
        flush();
        sign = -1;
      } else {
        buffer += c;
      }
    }
    flush();
    return total;
  }

  static bool _isOperator(String c) => c == '+' || c == '-';

  void _press(String key) {
    String next = expression;
    switch (key) {
      case 'AC':
        next = '';
      case '×':
        if (next.isNotEmpty) next = next.substring(0, next.length - 1);
      case '+':
      case '-':
        if (next.isEmpty) break;
        if (_isOperator(next[next.length - 1])) {
          next = next.substring(0, next.length - 1) + key;
        } else {
          next += key;
        }
      case '.':
        final int cut = next.lastIndexOf(RegExp(r'[+-]'));
        final String operand = cut < 0 ? next : next.substring(cut + 1);
        if (!operand.contains('.')) next += operand.isEmpty ? '0.' : '.';
      case '保存':
        onSubmit(double.parse(evaluate(expression).toStringAsFixed(2)));
        return;
      default:
        next += key;
    }
    if (next != expression) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = AppColorSpec.global(context);
    const List<List<String>> rows = <List<String>>[
      <String>['1', '2', '3', '×'],
      <String>['4', '5', '6', '+'],
      <String>['7', '8', '9', '-'],
      <String>['AC', '0', '.', '保存'],
    ];
    return Padding(
      padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int r = 0; r < rows.length; r++) ...<Widget>[
            if (r > 0) const SizedBox(height: AppSpacingSpec.gapXs),
            SizedBox(
              height: AppSpacingSpec.gapControl,
              child: Row(
                children: <Widget>[
                  for (int c = 0; c < rows[r].length; c++) ...<Widget>[
                    if (c > 0) const SizedBox(width: AppSpacingSpec.gapXs),
                    Expanded(
                      child: _Key(
                        label: rows[r][c],
                        primary: rows[r][c] == '保存',
                        danger: rows[r][c] == '×',
                        color: cs,
                        onTap: () => _press(rows[r][c]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.label,
    required this.primary,
    required this.danger,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final bool danger;
  final ColorScheme color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color background = primary
        ? color.primary
        : color.surfaceContainerLow;
    final Color foreground = primary
        ? color.onPrimary
        : danger
            ? context.tokens.expense
            : color.onSurface;
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(AppRadiusSpec.small),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadiusSpec.small),
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: theme.textTheme.titleMedium?.copyWith(
              color: foreground,
              fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
