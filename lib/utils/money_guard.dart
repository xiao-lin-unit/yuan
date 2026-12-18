import 'package:yuan/utils/money.dart';

/// 金额「元 → 分」边界的守卫（硬-23 入参约束的静态手段）。
///
/// 【为什么要有】[Money] 的口径是「落库 TEXT、累加 int 分、UI double 元」，
/// 但 `centsOf` 原来只是一个 `(v * 100).round()`，任何 double 都能过：
/// 传进 NaN / Infinity 会静默落库成脏值，传进超过 [MoneyGuard.maxAbsCents]
/// 的量级（例如把「分」误当「元」传，或把数量字段串进金额）会算出溢出
/// 的余额，而余额恒等式一旦被污染，账就没法对回来。
/// 此前守住这条边界全靠注释与代码审查，本文件把它变成入口处会抛错的约束。
///
/// 【用在哪】`Money.centsOf` 自身、以及 `AccountLedger._write` /
/// `AccountEntryDao.append` 这两个累加入口。**不取代** [Money.parse]
/// 的「非法字符串抛 ArgumentError」，两者是同一条边界的两端。
///
/// 【怎么抛】参数问题抛 [ArgumentError]，与项目既有「金额不合法一律
/// ArgumentError、由调用方 try/catch 提示用户」的口径一致；不吞、不
/// 夹默认 0。assert 只在 debug 生效，抛错在 release 同样生效。
abstract final class MoneyGuard {
  /// 单笔金额的绝对值上限（分）。1e11 分 = 10 亿元，远超个人记账量级，
  /// 留出余量只为拦住「单位传错 / 字段串位」这类量级事故，不限制真实业务。
  static const int maxAbsCents = 100000000000;

  /// 是否为可用于金额计算的有限数。NaN / ±Infinity 一律不成立。
  static bool isFiniteNum(num? v) => v != null && v.isFinite;

  /// 校验「元」值可安全换算成分，返回 [Money.centsOf] 的结果。
  ///
  /// 非法（null / NaN / 无穷）抛 [ArgumentError]；绝对值超
  /// [maxAbsCents] 抛 [ArgumentError]。
  ///
  /// 【不先用 assert 拦】这里原先还有一条 `assert(isFiniteNum(v))`，
  /// 结果是 debug 下抛 [AssertionError]、release 下 assert 失效漏过校验，
  /// 与「金额不合法一律 ArgumentError」的口径不一致，调用方的
  /// `on ArgumentError` 也接不住。非法入参只走下面这一个出口。
  static int centsOf(num? v, {String field = '金额'}) {
    if (!isFiniteNum(v)) {
      throw ArgumentError('$field 不是合法金额（空或超出可表示范围）: $v');
    }
    // 这里必须是纯换算：Money.centsOf 转调本方法做校验，若本方法再转回
    // Money.centsOf 就形成无限递归（任何金额换算都会栈溢出）。
    // 取整口径与落库一致：先按十进制字面量四舍五入到分（Money.fromYuan），
    // 再转回分，避免 1.005 这类半厘金额在「入账」和「落库」两处差一分钱。
    final int cents = Money.parse(Money.fromYuan(v!));
    assert(
      cents.abs() <= maxAbsCents,
      '$field 超出单笔上限（分）: $cents',
    );
    if (cents.abs() > maxAbsCents) {
      throw ArgumentError(
        '$field 超出单笔上限 ${Money.format(maxAbsCents)} 元，实际 ${Money.format(cents)} 元',
      );
    }
    return cents;
  }

  /// 校验已经是「分」的累加值。用于 append 重算余额后、落库前的自检：
  /// 一旦余额绝对值越过 [maxAbsCents]，说明上游把单位传错或累加链路被
  /// 污染，此时宁可整条事务回滚，也不要把脏余额落库。
  static int checkCents(int cents, {String field = '金额'}) {
    assert(
      cents.abs() <= maxAbsCents,
      '$field 超出单笔上限（分）: $cents',
    );
    if (cents.abs() > maxAbsCents) {
      throw ArgumentError(
        '$field 超出单笔上限 ${Money.format(maxAbsCents)} 元，实际 ${Money.format(cents)} 元',
      );
    }
    return cents;
  }
}
