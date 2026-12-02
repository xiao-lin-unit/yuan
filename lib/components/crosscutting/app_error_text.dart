import 'package:yuan/components/crosscutting/app_l10n.dart';

/// 【所属模块】components/crosscutting · 用户可见错误文案清洗（与 AppL10n 同层）
/// 【实现功能】把任意异常 / 字符串收敛成**可直接展示给用户的中文**：
///   ① 抹掉 Dart 运行时自带的英文前缀 —— `Invalid argument(s): `、
///      `Invalid arguments: `、`Bad state: `、`Exception: `、`FormatException: `、
///      `RangeError(...): `、`Assertion failed: ` 等（可叠加，大小写不敏感）；
///   ② 只取第一行、去掉堆栈片段；
///   ③ 剩余内容若仍命中内部错误特征（SQL、类名、堆栈帧、`Instance of`、
///      类型不匹配、空指针断言等）→ 回落到 [fallback] 通用中文文案。
///   典型场景：`throw ArgumentError('转出账户与转入账户不能相同')` 的
///   `toString()` 是 `Invalid argument(s): 转出账户与转入账户不能相同`，
///   旧代码 `'$e'` 直接把它塞进 SnackBar，用户看到一句英文夹中文；
///   本工具清洗后只剩业务中文。
/// 【使用限制】**全库唯一入口**：所有 `catch` 里要展示给用户的异常，一律
///   `AppErrorText.of(e)`，禁止再写 `'$e'` / `e.toString()` / `'$error'`；
///   `debugPrint` 日志不受本约束（日志要保留原始英文便于排障）。
///   本文件不写中文文案（除正则里的运行时英文特征），中文一律走 [AppL10n]；
///   不 import `lib/screens/`、不持有 BuildContext、不碰 DB。
///   `AppFeedback.message` 内部会再调一次 [sanitize] 作为总闸，因此即便某个
///   调用点漏改，也不会把英文前缀漏到界面上。
/// 【入参与结果】`of(Object? error, {String? fallback})` 收任意对象：null /
///   空串 / 内部错误 → `fallback ?? AppL10n.genericError`；String 直接清洗；
///   其它对象先 `toString()` 再清洗。返回**非空 String**，可直接放进 Text /
///   SnackBar / Dialog。`sanitize(String, {String? fallback})` 同规则，
///   供 AppFeedback 对已拼好的文案做兜底清洗。
/// 【异常与调用方处理】不抛异常；`toString()` 本身极少抛错，若抛则属对象实现
///   缺陷、不在本工具兜底范围。调用方无需 try/catch，但**不得**把本工具的
///   返回值再与原始 `e` 拼接（会把英文带回来）；需要场景前缀时写
///   `'保存失败：${AppErrorText.of(e)}'`。
abstract final class AppErrorText {
  const AppErrorText._();

  /// Dart / 框架异常 `toString()` 自带的英文前缀。
  /// 词边界 `\b` 防止把 `DatabaseException` 里的 `Exception` 误剥成 `Database`；
  /// 可选括号组覆盖 `Invalid argument(s)` 与 `ArgumentError.value(...)` 两种形态。
  static final RegExp _runtimePrefix = RegExp(
    r'\b(?:Invalid arguments?|Invalid value|Bad state|RangeError|ArgumentError|'
    r'StateError|FormatException|UnsupportedError|UnimplementedError|'
    r'NoSuchMethodError|LateInitializationError|Assertion failed|Exception|Error)'
    r'\s*(?:\([^)]*\))?\s*[:：]\s*',
    caseSensitive: false,
  );

  /// 剥完前缀仍明显是「内部错误 / 堆栈」的特征 → 不给用户看，回落通用文案。
  static final RegExp _internal = RegExp(
    r"sql\s|args\s*\[|DatabaseException|dart:|package:|#\d|Stack Trace|"
    r"Instance of '|is not a subtype|Null check operator|Failed assertion|"
    r"NoSuchMethodError|PathNotFoundException|FileSystemException|"
    r"SocketException|LateInitializationError|Unsupported operation|"
    r"UnimplementedError|Invalid arguments?",
    caseSensitive: false,
  );

  /// 【所属模块】components/crosscutting · 用户可见错误文案清洗 · 兜底总闸
  /// 【实现功能】对**已经拼好的整段文案**做清洗，抹掉任何位置的运行时英文
  ///   前缀（调用方常写成 `'保存失败：$e'`，前缀不在开头，故用全局替换而非
  ///   `^` 锚定），截断堆栈行，命中内部特征则回落中文兜底。
  /// 【使用限制】由 `AppFeedback.message` 自动调用；业务层显式清洗请用 [of]。
  ///   不会改动正常中文文案（不含前缀与内部特征时原样返回，仅去首尾空白）。
  /// 【入参与结果】[text] 必填；[fallback] 选填，命中内部特征或清洗后为空时
  ///   返回它（默认 `AppL10n.genericError`）。返回非空 String。
  /// 【异常与调用方处理】不抛异常；调用方无需 try/catch。
  static String sanitize(String text, {String? fallback}) {
    final String generic = fallback ?? AppL10n.genericError;
    String t = text.trim();
    if (t.isEmpty) return generic;

    // ① 只取第一行（堆栈 / 多行 SQL 一律不进用户提示）。
    t = t.split('\n').first.trim();

    // ② 全局剥前缀，可叠加（如 `Exception: Invalid argument(s): xxx`）。
    //    反复替换直到不再变化，避免正则一次只吃一层。
    String prev;
    do {
      prev = t;
      t = t.replaceAll(_runtimePrefix, '').trim();
    } while (t != prev && t.isNotEmpty);

    // ③ 内部错误 / 堆栈特征 → 中文兜底，不暴露类名与路径。
    if (t.isEmpty || _internal.hasMatch(t)) return generic;
    return t;
  }

  /// 【所属模块】components/crosscutting · 用户可见错误文案清洗 · 异常入口
  /// 【实现功能】把 [error] 转成可直接展示的中文；String 直接交给 [sanitize]，
  ///   其它对象取 `toString()` 再清洗。
  /// 【使用限制】**全库所有 catch 的用户提示只走这里**；日志打印仍用原始 `e`。
  ///   不要与原始 `e` 再拼接，场景前缀写成 `'保存失败：${AppErrorText.of(e)}'`。
  /// 【入参与结果】[error] 可为 null；[fallback] 选填；返回非空 String，
  ///   调用方直接传给 `AppFeedback.of(context).error(...)` 等反馈入口。
  /// 【异常与调用方处理】不抛异常；调用方无需 try/catch。
  static String of(Object? error, {String? fallback}) {
    if (error == null) return fallback ?? AppL10n.genericError;
    if (error is String) return sanitize(error, fallback: fallback);
    return sanitize(error.toString(), fallback: fallback);
  }
}
