/// 流水来源常量（账户流水 `account_entries.record_source`、资债还款计划
/// `record_source` 的取值真源）。
///
/// 【为什么要有这个文件】来源列是 `TEXT`，历史上靠各调用点手写
/// `'user'` / `'auto'` 字面量传递：拼错编译器不报、落到库里成了第三种
/// 来源，日后对账「这笔是用户发起还是软件生成」就说不清。财务软件的
/// 来源字段一旦不可信，核对就失去依据，因此把全部合法取值集中为常量，
/// 调用点一律引用常量、不再写字面量。
///
/// 【边界】本文件只定义取值，不校验、不改写历史数据；库里已落的老值
/// 沿用同一套字面量，常量值与 DDL 默认值逐字一致（账户流水默认
/// `user`，资债还款计划默认 `auto`），因此不产生迁移。
/// 利率、比例、数量不是金额，与 [Money] 无关。
abstract final class RecordSource {
  /// 用户主动发起的动作（记一笔、转账、还款、买入卖出提现等）。
  /// 与 `account_entries.record_source` 的 DDL 默认值逐字一致。
  static const String user = 'user';

  /// 软件按计划自动生成（逐期还款计划、逐期收益等），用户只填动作输入。
  /// 与资债还款计划表的 DDL 默认值逐字一致。
  static const String auto = 'auto';

  /// 全部合法取值。校验入口（参数断言、导入校验）一律以此为准，
  /// 不要在各处另抄一份列表。
  static const List<String> all = <String>[user, auto];

  /// 是否为已登记的合法来源。
  static bool isValid(String? s) => s != null && all.contains(s);
}
