import 'package:flutter_test/flutter_test.dart';

import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/form/validators.dart';

/// 地基：可组合的纯 Dart 校验器（FieldConfig.validators 的唯一来源）。
void main() {
  group('长度类校验', () {
    test('minLen / maxLen 边界', () {
      final V<String> min = Vd.minLen(3);
      final V<String> max = Vd.maxLen(5);
      expect(min('ab', <String, dynamic>{}), AppL10n.tr('form.minLen', args: {'n': 3}));
      expect(min('abc', <String, dynamic>{}), isNull);
      expect(max('abcdef', <String, dynamic>{}), isNotNull);
      expect(max('abcde', <String, dynamic>{}), isNull);
    });

    test('null 按空串处理，不抛异常', () {
      expect(Vd.minLen(1)(null, <String, dynamic>{}), isNotNull);
      expect(Vd.maxLen(1)(null, <String, dynamic>{}), isNull);
    });

    test('自定义文案优先', () {
      expect(Vd.minLen(3, '太短')(null, <String, dynamic>{}), '太短');
    });
  });

  group('数值类校验', () {
    test('min / max 按 0 兜底 null', () {
      expect(Vd.min(10)(null, <String, dynamic>{}), isNotNull);
      expect(Vd.min(0)(null, <String, dynamic>{}), isNull);
      expect(Vd.max(10)(null, <String, dynamic>{}), isNull);
      expect(Vd.max(10)(11, <String, dynamic>{}), isNotNull);
    });

    test('regex：null 放行，不匹配报文案', () {
      final V<String> onlyDigits = Vd.regex(RegExp(r'^\d+$'), '只能数字');
      expect(onlyDigits(null, <String, dynamic>{}), isNull);
      expect(onlyDigits('123', <String, dynamic>{}), isNull);
      expect(onlyDigits('12a', <String, dynamic>{}), '只能数字');
    });
  });

  group('组合校验', () {
    test('all 短路返回第一条错误', () {
      final V<String> v = Vd.all<String>(<V<String>>[
        Vd.minLen(3, '太短'),
        Vd.maxLen(5, '太长'),
      ]);
      expect(v('ab', <String, dynamic>{}), '太短');
      expect(v('abcdef', <String, dynamic>{}), '太长');
      expect(v('abcd', <String, dynamic>{}), isNull);
    });

    test('cross 读取其它字段后判定', () {
      final V<String> same = Vd.cross<String>(
        (Map<String, dynamic> all) =>
            all['a'] == all['b'] ? null : '两次不一致',
      );
      expect(same('x', <String, dynamic>{'a': 1, 'b': 1}), isNull);
      expect(same('x', <String, dynamic>{'a': 1, 'b': 2}), '两次不一致');
    });
  });
}
