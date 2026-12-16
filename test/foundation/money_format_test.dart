import 'package:flutter_test/flutter_test.dart';

import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/utils/money_format.dart';

/// 地基：全软件唯一的金额格式化入口（设计想法 10.4）。
/// 数据层金额恒为正，显示层符号只由 [AccountDirection] 决定。
void main() {
  group('MoneyFormat 基础格式', () {
    test('精确到分', () {
      expect(MoneyFormat.yuan(8320), '¥8,320.00');
      expect(MoneyFormat.yuan(0), '¥0.00');
      expect(MoneyFormat.yuan(-186.5), '¥-186.50');
    });

    test('整数档', () {
      expect(MoneyFormat.yuan0(8320), '¥8,320');
      expect(MoneyFormat.yuan0(0), '¥0');
    });

    test('万元切换：≥10000 显示万，否则整数档', () {
      expect(MoneyFormat.compact(9999), '¥9,999');
      expect(MoneyFormat.compact(10000), '1.0 万');
      expect(MoneyFormat.compact(125000), '12.5 万');
      expect(MoneyFormat.compact(-12500), '-1.3 万');
    });

    test('空额度显示「—」而不是 0', () {
      expect(MoneyFormat.orDash(null), '—');
      expect(MoneyFormat.orDash(5000), '¥5,000');
    });
  });

  group('MoneyFormat 符号口径（视觉锚点＝剩余可用金额）', () {
    test('入账加、出账用真减号 U+2212', () {
      expect(
        MoneyFormat.signed(AccountDirection.inbound, 8000),
        '+¥8,000.00',
      );
      expect(
        MoneyFormat.signed(AccountDirection.outbound, 186),
        '−¥186.00',
      );
    });

    test('信用卡消费出账、还款入账与储蓄类同一规则', () {
      // 回归点：信用卡不再按「已用额度」口径反号。
      expect(
        MoneyFormat.signed(AccountDirection.outbound, 200),
        '−¥200.00',
      );
      expect(
        MoneyFormat.signed(AccountDirection.inbound, 200),
        '+¥200.00',
      );
    });

    test('差额显示 +/−', () {
      expect(MoneyFormat.delta(70), '+¥70.00');
      expect(MoneyFormat.delta(-70), '−¥70.00');
      expect(MoneyFormat.delta(0), '+¥0.00');
    });
  });
}
