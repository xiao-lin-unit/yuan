import 'package:flutter_test/flutter_test.dart';

import 'package:yuan/utils/money.dart';
import 'package:yuan/utils/money_guard.dart';

/// 地基：全库金额口径（《账户表结构草案》全局约定 2 / 10.6 / 附录 D）。
/// 落库 TEXT、累加 int 分、UI double 元；非法金额一律抛错，不静默吞成 0。
/// 守卫的两种抛法：debug 下先触发 assert，release 下抛 ArgumentError。
/// 契约只要求「非法金额必须抛错，不静默成 0」，两者都算通过。
final Matcher _rejects = throwsA(
  anyOf(isA<ArgumentError>(), isA<AssertionError>()),
);

void main() {
  group('Money.parse：字符串 → 分', () {
    test('空值与 null 视为 0', () {
      expect(Money.parse(null), 0);
      expect(Money.parse(''), 0);
    });

    test('整数 / 一位小数 / 两位小数', () {
      expect(Money.parse('0'), 0);
      expect(Money.parse('1'), 100);
      expect(Money.parse('1.5'), 150);
      expect(Money.parse('12.34'), 1234);
      expect(Money.parse('99999999.99'), 9999999999);
    });

    test('负号保留', () {
      expect(Money.parse('-1'), -100);
      expect(Money.parse('-0.01'), -1);
    });

    test('非法格式抛 ArgumentError，不静默成 0', () {
      for (final String bad in <String>[
        '1,000',
        '1.234',
        '1e3',
        '+1',
        '.5',
        '1.',
        'abc',
        ' 1',
        '１',
      ]) {
        expect(
          () => Money.parse(bad),
          throwsA(isA<ArgumentError>()),
          reason: '应拒绝非法金额 "$bad"',
        );
      }
    });

    test('isValid 与 parse 口径一致', () {
      expect(Money.isValid('12.34'), isTrue);
      expect(Money.isValid('-0.5'), isTrue);
      expect(Money.isValid('12.345'), isFalse);
      expect(Money.isValid(null), isFalse);
      expect(Money.isValid(''), isFalse);
    });
  });

  group('Money.format：分 → 字符串', () {
    test('两位小数以内，去尾零', () {
      expect(Money.format(0), '0');
      expect(Money.format(5), '0.05');
      expect(Money.format(50), '0.5');
      expect(Money.format(100), '1');
      expect(Money.format(1234), '12.34');
      expect(Money.format(-1234), '-12.34');
    });

    test('parse / format 往返守恒（含负数与小数边界）', () {
      for (final int cents in <int>[
        -100000000000,
        -12345,
        -100,
        -1,
        0,
        1,
        99,
        100,
        999,
        100000000000,
      ]) {
        expect(Money.parse(Money.format(cents)), cents, reason: '$cents');
      }
    });

    test('fromYuan 按十进制字面量四舍五入到分', () {
      expect(Money.fromYuan(0.005), '0.01');
      expect(Money.fromYuan(12.34), '12.34');
      expect(Money.fromYuan(8320), '8320');
      expect(Money.fromYuan(-0.004), '0');
      // 回归点：1.005 的二进制值略小于真值，(v*100).round() 会得到 1.00；
      // 按十进制字面量「第三位 ≥5 进一」应为 1.01。
      expect(Money.fromYuan(1.005), '1.01');
      expect(Money.fromYuan(2.675), '2.68');
      expect(Money.fromYuan(1.004), '1');
      expect(Money.fromYuan(-1.005), '-1.01');
      // 浮点运算的尾巴（0.1 + 0.2）也必须落到 0.3。
      expect(Money.fromYuan(0.1 + 0.2), '0.3');
      // 进位跨越整数位
      expect(Money.fromYuan(9.999), '10');
      expect(Money.fromYuan(0.999), '1');
    });

    test('fromYuan 拒绝 NaN / 无穷，不落脏值', () {
      expect(() => Money.fromYuan(double.nan), _rejects);
      expect(() => Money.fromYuan(double.infinity), _rejects);
    });
  });

  group('Money.centsOf / MoneyGuard：元 → 分的边界守卫', () {
    test('正常金额换算成分', () {
      expect(Money.centsOf(0), 0);
      expect(Money.centsOf(12.34), 1234);
      expect(Money.centsOf(0.1 + 0.2), 30);
      expect(Money.centsOf(-99.99), -9999);
      // 入账取整与落库同一口径：1.005 元按十进制四舍五入是 101 分。
      expect(Money.centsOf(1.005), 101);
      expect(Money.centsOf(2.675), 268);
    });

    test('NaN / 无穷 抛错', () {
      expect(() => MoneyGuard.centsOf(double.nan), _rejects);
      expect(() => MoneyGuard.centsOf(double.infinity), _rejects);
      expect(() => MoneyGuard.centsOf(double.negativeInfinity), _rejects);
      expect(() => MoneyGuard.centsOf(null), _rejects);
    });

    test('超单笔上限（10 亿元）抛错', () {
      expect(() => MoneyGuard.centsOf(1000000000.01), _rejects);
      expect(MoneyGuard.centsOf(1000000000), 100000000000);
    });

    test('checkCents 对累计值同样设上限', () {
      expect(MoneyGuard.checkCents(100000000000), 100000000000);
      expect(() => MoneyGuard.checkCents(100000000001), _rejects);
    });

    test('Money.centsOf 与 MoneyGuard.centsOf 是同一个守卫（不得递归）', () {
      // 回归点：Money.centsOf 必须直接算出分值，不能转调 MoneyGuard
      // 而又被 MoneyGuard 转调回来，否则任何金额换算都会栈溢出。
      expect(Money.centsOf(1.23), 123);
      expect(() => Money.centsOf(double.nan), _rejects);
    });
  });
}
