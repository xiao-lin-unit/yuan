import 'package:yuan/utils/money_guard.dart';

/// 全库唯一的金额工具类（《账户表结构草案》全局约定 2 / 要-6b）。
///
/// 【为什么落库是字符串、计算是整数】
/// SQLite 的 REAL 是 IEEE754 双精度，0.1 + 0.2 != 0.3；DECIMAL(18,2)
/// 在 SQLite 里只是亲和性、不强制小数位。因此金额列一律 `TEXT` 存
/// 十进制字符串，parse 成「分」的 [int] 再加减，format 回字符串落库。
/// **内部禁用 double**，不引第三方 decimal 依赖；金额累计列统一走 [addText]。
///
/// 【桥接】模型层仍用 double（元）给 UI / Controller，只在 fromMap /
/// toMap 的边界做转换；[AccountEntryDao.append] 的累加链路全程走
/// [parse] / [format] 的整数分，所以「保存不丢精度」与「现有页面零改动」
/// 同时成立。利率、比例、数量不是金额，仍用 REAL 小数。
///
/// 【边界守卫】[centsOf] 已接入 [MoneyGuard]：NaN / 无穷 / 超单笔上限
/// 会抛 [ArgumentError]，不再静默落库。此前这条边界只靠注释与审查维持。
abstract final class Money {
  /// 落库格式：最多 2 位小数、允许负号、禁千分位 / 科学计数法 / 前导 +。
  static final RegExp _format = RegExp(r'^-?\d+(\.\d{1,2})?$');

  static const int scale = 100;

  static bool isValid(String? s) =>
      s != null && _format.hasMatch(s);

  /// 十进制字符串 → 分。非法格式抛 ArgumentError（不静默吞成 0）。
  static int parse(String? s) {
    if (s == null || s.isEmpty) return 0;
    if (!_format.hasMatch(s)) {
      throw ArgumentError('金额格式不合法: $s');
    }
    final bool neg = s.startsWith('-');
    final String body = neg ? s.substring(1) : s;
    final List<String> parts = body.split('.');
    final int yuan = int.parse(parts[0]);
    final int cents = parts.length == 1
        ? 0
        : int.parse(parts[1].padRight(2, '0'));
    final int v = yuan * scale + cents;
    return neg ? -v : v;
  }

  /// 分 → 十进制字符串（最多 2 位小数，负号保留）。
  static String format(int cents) {
    final bool neg = cents < 0;
    final int v = neg ? -cents : cents;
    final int yuan = v ~/ scale;
    final int frac = v % scale;
    final String body = frac == 0
        ? '$yuan'
        : (frac % 10 == 0
            ? '$yuan.${frac ~/ 10}'
            : '$yuan.${frac.toString().padLeft(2, '0')}');
    return neg ? '-$body' : body;
  }

  /// 字符串 → double 元，仅供模型字段展示用，不参与累加。
  static double yuan(String? s) => parse(s) / scale;

  /// double 元 → 字符串，供 toMap 落库（四舍五入到分）。
  ///
  /// 【为什么按十进制字面量取整，而不是 `(v * 100).round()`】
  /// `1.005 * 100` 在 IEEE754 里是 `100.49999999999999`，直接 round 会得到
  /// 1.00，用户看到的「四舍五入」和实际落库差一分。Dart 的 `double.toString()`
  /// 给的是能往返的最短十进制字面量（1.005 → "1.005"），按这个字符串做
  /// 「第三位小数 ≥5 进一」才是账面上的四舍五入。极端量级会退化成指数形式，
  /// 此时回落到浮点换算（金额上限 10 亿元，正常不会走到）。
  static String fromYuan(num v) {
    if (v is double && !v.isFinite) {
      throw ArgumentError('金额必须是有限数: $v');
    }
    final String s = v.toString();
    if (s.contains('e') || s.contains('E')) {
      return format((v * scale).round());
    }
    final bool neg = s.startsWith('-');
    final String body = neg ? s.substring(1) : s;
    final int dot = body.indexOf('.');
    final String intPart = dot < 0 ? body : body.substring(0, dot);
    final String frac = dot < 0 ? '' : body.substring(dot + 1);
    final int yuanPart = int.parse(intPart);
    final int centsPart =
        frac.isEmpty ? 0 : int.parse(frac.padRight(2, '0').substring(0, 2));
    // 第 3 位小数决定进位；负数按绝对值四舍五入后补符号（与 format 一致）。
    final bool carry = frac.length > 2 && int.parse(frac[2]) >= 5;
    final int total = yuanPart * scale + centsPart + (carry ? 1 : 0);
    return format(neg ? -total : total);
  }

  /// double 元 → 分，供 append 计算增量。
  ///
  /// 【边界守卫】换算本身只做四舍五入，合法性由 [MoneyGuard.centsOf]
  /// 在累加入口把关（NaN / 无穷 / 超量级抛 ArgumentError）。本方法保留
  /// 为纯换算，内部已转调守卫，因此所有走到 [centsOf] 的调用点自动受保护；
  /// 若某处确实需要跳过校验（仅有展示用途），改用 `fromYuan` 或
  /// `parse(fromYuan(v))`，不要另开一条换算口子。
  static int centsOf(num v) => MoneyGuard.centsOf(v);

  /// 库内金额值 → 整数分（TEXT 走 [parse]、num 走 [centsOf]）。
  ///
  /// 与 [parse] 的区别是容错：null / 空串 / 非法格式按 0，保持旧
  /// `_num` 读库值的语义，不让一条历史脏数据把整笔事务掀翻。
  static int centsOfText(Object? v) {
    if (v == null) return 0;
    if (v is num) return centsOf(v);
    final String s = v.toString().trim();
    return isValid(s) ? parse(s) : 0;
  }

  /// 整数分 → 落库字符串，纯整数拼接、不经 double。
  ///
  /// [padZeros] 只决定字符串形态：false 与 `format` 一致（去尾零，
  /// `20` / `20.5`，对应 `_fmt` / `_numText` 口径）；true 固定两位
  /// （`20.00`，对应 `toStringAsFixed(2)` 口径）。两者都能被 [parse] 读回。
  static String fromCents(int cents, {bool padZeros = false}) {
    if (!padZeros) return format(cents);
    final bool neg = cents < 0;
    final int v = neg ? -cents : cents;
    final String body =
        '${v ~/ scale}.${(v % scale).toString().padLeft(2, '0')}';
    return neg ? '-$body' : body;
  }

  /// 金额累计列的唯一出口：库内旧值 + 本次增量，全程整数分。
  ///
  /// 旧写法 `_fmt(_num(row['col']) + delta, 2)` 先把 TEXT 金额转 double
  /// 再相加，IEEE754 噪声（`19.99 + 0.005 = 19.994999999999997`）会让
  /// `toStringAsFixed(2)` 把账面该进的一分抹掉。这里旧值走
  /// [centsOfText]、增量走 [centsOf]（含 MoneyGuard 边界校验），相加后
  /// 由 [fromCents] 格式化，任何时点精确到分。
  ///
  /// [padZeros] 传给 [fromCents]，用于对齐各服务原有的落库字符串形态。
  static String addText(Object? oldText, num delta, {bool padZeros = false}) =>
      fromCents(centsOfText(oldText) + centsOf(delta), padZeros: padZeros);

  /// 分 → double 元，供 append 返回值 / 展示。
  static double toYuan(int cents) => cents / scale;

  /// 逐位整数相加的helper（保留显式入口，便于以后接定点乘除）。
  static int add(int a, int b) => a + b;
}
