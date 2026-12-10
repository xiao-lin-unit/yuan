import 'package:yuan/components/crosscutting/app_l10n.dart';

/// 【所属模块】components/form · 校验器集合
/// 【实现功能】可组合的纯 Dart 校验器，供 `FieldConfig.validators` 使用；新增校验器不改 FormController。
/// 【使用限制】错误文案走 AppL10n；`required` 由 FieldConfig 基类统一处理，配置里不要再叠加必填校验；同步即时执行，异步走 asyncValidators。
/// 【入参与结果】`V<T> = String? Function(T?, Map)`；`Vd.minLen/maxLen/regex/min/max/all/cross` 返回校验器；`cross(check)` 的 check 返回 null 表示通过。
/// 【异常与调用方处理】不抛异常；`V<num>` 的 min/max 在 v == null 时按 0 处理，调用方需自行保证必填仍由 required 负责；`cross` 不能替代 required。
typedef V<T> = String? Function(T? v, Map<String, dynamic> all);

class Vd {
  const Vd._();

  static V<String> minLen(int n, [String? msg]) => (v, _) =>
      (v ?? '').length < n
          ? (msg ?? AppL10n.tr('form.minLen', args: {'n': n}))
          : null;

  static V<String> maxLen(int n, [String? msg]) => (v, _) =>
      (v ?? '').length > n
          ? (msg ?? AppL10n.tr('form.maxLen', args: {'n': n}))
          : null;

  static V<String> regex(RegExp re, String msg) =>
      (v, _) => (v == null || re.hasMatch(v)) ? null : msg;

  static V<num> min(num n, [String? msg]) => (v, _) =>
      (v ?? 0) < n ? (msg ?? AppL10n.tr('form.min', args: {'n': n})) : null;

  static V<num> max(num n, [String? msg]) => (v, _) =>
      (v ?? 0) > n ? (msg ?? AppL10n.tr('form.max', args: {'n': n})) : null;

  static V<T> all<T>(List<V<T>> list) => (v, all) {
        for (final f in list) {
          final e = f(v, all);
          if (e != null) return e;
        }
        return null;
      };

  static V<T> cross<T>(String? Function(Map<String, dynamic> all) check) =>
      (_, all) => check(all);
}
