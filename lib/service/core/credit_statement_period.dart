/// 信用卡账单周期与「本期应还」展示值的数据契约（G9 / 契-13 的实现落点）。
///
/// 【所属模块】service/core · 账单周期（纯计算，不碰 DB / UI）
/// 【实现功能】按 `account_credit.statement_day` 切出「上月 S 日 ~ 本月 S−1 日」
///             的账单周期，给出周期键、区间与出账日；「本期应还」按出账日
///             的 `balance_after` 快照现算，不建账单表、不落表、不写流水。
/// 【使用限制】周期边界只认 `statement_day`（账单日）；章程里的 `booking_day`
///             是计息入账日，不参与切分。本文件不引组件层 / 不读主题，
///             DAO、Controller、页面共用同一份口径。`due_day` 只影响提醒日期，
///             不影响本期应还金额。
/// 【入参与结果】`creditStatementPeriodOf(now, statementDay)` 返回
///             `CreditStatementPeriod`：`key` 是出账日所在月 `YYYY-MM`，
///             `start` 含、`end` 不含（即出账日），`label` 是
///             `YYYY-MM-DD ~ YYYY-MM-DD`。`CreditStatementDue` 由 Controller
///             装配，字段单位是元（double），调用方必须 await。
/// 【异常与调用方处理】`statementDay` 越界钳到 1..31、小月钳到月末，本文件
///             不抛异常；调用方需自行处理「账单日未填」「账单金额为 0」
///             「出账后又发生新消费」三种展示边界，并标注「以账单为准」。

int _clampDay(int year, int month, int day) {
  final int last = DateTime(year, month + 1, 0).day;
  return day > last ? last : day;
}

String _ym(int year, int month) =>
    '$year-${month.toString().padLeft(2, '0')}';

String _ymd(DateTime d) => d.toString().substring(0, 10);

/// 一期账单周期（不可变）。
class CreditStatementPeriod {
  const CreditStatementPeriod({
    required this.key,
    required this.start,
    required this.end,
    required this.statementDay,
  });

  /// 出账日所在自然月 `YYYY-MM`，与 `account_credit.last_period_key` 同源。
  final String key;

  /// 本期起点（含）= 上期出账日。
  final DateTime start;

  /// 本期终点（不含）= 本期出账日，也是「本期应还」的取数时点。
  final DateTime end;

  /// 账单日 / 出账日（每月几号）。
  final int statementDay;

  /// 「上月 20 日 ~ 本月 19 日」这样的可读区间。
  String get label =>
      '${_ymd(start)} ~ ${_ymd(DateTime(end.year, end.month, end.day - 1))}';
}

/// 求「当前该看哪一期账单」：取最近一个**已经过去**的账单日作出账日。
///
/// `now.day >= S` → 出账日 = 本月 S 日，周期 = 上月 S ~ 本月 S−1；
/// `now.day <  S` → 出账日 = 上月 S 日，周期 = 上上月 S ~ 上月 S−1。
/// `DateTime(y, m±n, d)` 由 Dart 自动跨年 / 跨月，小月按 [_clampDay] 钳到月末。
CreditStatementPeriod creditStatementPeriodOf(
  DateTime now,
  int statementDay,
) {
  final int s = statementDay < 1 ? 1 : (statementDay > 31 ? 31 : statementDay);
  final DateTime out;
  final DateTime start;
  if (now.day >= s) {
    out = DateTime(now.year, now.month, _clampDay(now.year, now.month, s));
    start = DateTime(
        now.year, now.month - 1, _clampDay(now.year, now.month - 1, s));
  } else {
    out = DateTime(
        now.year, now.month - 1, _clampDay(now.year, now.month - 1, s));
    start = DateTime(
        now.year, now.month - 2, _clampDay(now.year, now.month - 2, s));
  }
  return CreditStatementPeriod(
    key: _ym(out.year, out.month),
    start: start,
    end: out,
    statementDay: s,
  );
}

/// 「本期应还」展示值（不落表）。
class CreditStatementDue {
  const CreditStatementDue({
    required this.period,
    required this.billed,
    required this.paidSinceStatement,
    required this.currentBalance,
  });

  final CreditStatementPeriod period;

  /// 本期账单应还额 = 出账日 00:00 时的累计欠款（含上期未还、已减本期
  /// 还款、已加息费），从最后一笔 `balance_after` 反查，不存快照。
  final double billed;

  /// 出账日之后已发生的还款入账合计。
  final double paidSinceStatement;

  /// 当前累计欠款（`accounts.balance`），含出账后新增消费 / 息费。
  final double currentBalance;

  /// 本期账单剩余待还（不含出账后新增消费，故与 currentBalance 不相等是正常的）。
  double get remaining {
    final double v = billed - paidSinceStatement;
    return v > 0 ? v : 0;
  }
}
