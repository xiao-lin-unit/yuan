/// 【所属模块】database/ledger · 资债记录来源标记
/// 【实现功能】集中定义资产/负债记录的 entry_type 取值与判定：opening（期初事实录入）、
///   backlog（历史补录）、trade（交易动作）、derived（系统派生）。在记录类型（kind）之外
///   再标一行「这条记录从哪来」，让「期初 / 补录 / 真实交易」在数据层可区分，不再靠注释维持。
/// 【使用限制】纯常量与纯函数，无副作用、不碰数据库；落库一律写本文件常量，禁止再写字面量。
///   账户流水 entry_type（expense / credit_repay 等）是另一套口径，不在本文件范围内。
/// 【入参与结果】of / isOpening / isBacklog / isTrade / isDerived / isKnown 收 String? 返回判定结果；
///   normalize 收任意 String? 返回合法取值，无法识别回落 [trade]（迁移期历史行按交易动作理解）。
/// 【异常与调用方处理】不抛异常；调用方拿到 null（of）时应按「未标来源」处理，不得强转。
class AzEntryType {
  const AzEntryType._();

  /// 期初事实录入：新建资产时登记的事实（初始买入、起始持仓）。
  static const String opening = 'opening';

  /// 历史补录：过去已发生、事后登记的事实（补录批次、按周期补齐的收益）。
  static const String backlog = 'backlog';

  /// 交易动作：用户在资产存续期主动登记的资金动作（买入 / 卖出 / 出租 / 收益到账）。
  static const String trade = 'trade';

  /// 系统派生：由规则自动派生、非用户逐笔登记的记录（预留）。
  static const String derived = 'derived';

  /// 历史记录列表里「期初事实录入」行的展示文案（新增录入 · 初始买入）。
  static const String openingLabel = '初始买入 · 期初';

  /// 全部合法取值；顺序即校验与迁移回填的优先级。
  static const List<String> all = <String>[opening, backlog, trade, derived];

  /// 【实现功能】原样返回合法值，无法识别返回 null。
  static String? of(String? v) => all.contains(v) ? v : null;

  /// 【实现功能】归一化：null / 空串 / 无法识别一律回落 [trade]。
  static String normalize(String? v) => of(v) ?? trade;

  /// 【实现功能】判定是否为期初事实录入。
  static bool isOpening(String? v) => v == opening;

  /// 【实现功能】判定是否为历史补录。
  static bool isBacklog(String? v) => v == backlog;

  /// 【实现功能】判定是否为交易动作。
  static bool isTrade(String? v) => v == trade;

  /// 【实现功能】判定是否为系统派生。
  static bool isDerived(String? v) => v == derived;

  /// 【实现功能】判定是否为可识别的合法取值。
  static bool isKnown(String? v) => of(v) != null;
}
