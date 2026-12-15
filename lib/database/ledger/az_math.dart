import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/database/ledger/az_schema.dart';

/// 一个类型组在 home 页上的汇总数字。
/// 【所属模块】database/ledger · 资债统计
/// 【实现功能】承载某类型组的展示数据：组名、成员类型数、条目数、按类型块拆开的明细、金额合计。
/// 【使用限制】不可变；total 只作展示，不写回数据库。
/// 【入参与结果】构造收 groupKey / label / side / typeBlocks / entryCount / total；消费方只读字段。
/// 【异常与调用方处理】不抛异常；调用方按 entryCount==0 渲染空组提示。
class AzGroupStat {
  const AzGroupStat({
    required this.groupKey,
    required this.label,
    required this.side,
    required this.typeBlocks,
    required this.entryCount,
    required this.total,
  });

  final String groupKey;
  final String label;
  final String side;
  final List<AzTypeBlock> typeBlocks;
  final int entryCount;
  final double total;
}

/// 组内一个具体类型的条目块。
/// 【所属模块】database/ledger · 资债统计
/// 【实现功能】承载「A4（股票）」这类具体类型及其条目列表与小计。
/// 【使用限制】不可变；rows 来自 AzData 主表快照，不含次表行。
/// 【入参与结果】构造收 spec / rows / total；消费方只读字段。
/// 【异常与调用方处理】不抛异常；rows 为空时调用方渲染「暂无」。
class AzTypeBlock {
  const AzTypeBlock({required this.spec, required this.rows, required this.total});

  final AzTypeSpec spec;
  final List<AzRecord> rows;
  final double total;
}

/// 纯内存统计：按类型组聚合、算资产 / 负债合计。不读库、无副作用。
/// 【所属模块】database/ledger · 资债统计
/// 【实现功能】把 AzData 按 AzSchema.groups 整理成 home 页要的类型组汇总；资产侧按类型现算当前值，负债侧取剩余待还本金，再算总资产 / 总负债 / 净资产。
/// 【使用限制】纯内存派生，不写库、不通知；金额列一律经 AzRecord.money 解析；挂卡分期不进总负债合计（草案主表标注 2）。
/// 【入参与结果】groupStats 收 AzData 与 side，返回 `List<AzGroupStat>`；assetCurrentValueOf 收主表行与类型返回 double?；assetsTotal / liabilitiesTotal / netWorth 收 AzData 返回 double。
/// 【异常与调用方处理】不抛异常；金额字符串非法按 0 处理，调用方需保证录入层已校验格式。
class AzMath {
  const AzMath._();

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】判断候选金额列是否有可展示的值（NULL / 空串视为无值）。
  /// 【使用限制】只读；只供 valueOf 内部使用。
  /// 【入参与结果】收任意单元格值；返回 bool。
  /// 【异常与调用方处理】不抛异常。
  static bool _hasValue(Object? v) =>
      v != null && v.toString().trim().isNotEmpty;

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】从一条主表行 + 其次表行里挑一个用于展示的金额：优先当前估值 / 剩余待还本金 / 总成本 / 金额类列；跳过 NULL / 空串候选；home 页条目也调它。
  /// 【使用限制】只读；返回值只用于展示与小计，不写回数据库。
  /// 【入参与结果】收 data / main / spec；返回 double。
  /// 【异常与调用方处理】不抛异常；无可用列返回 0。
  static double valueOf(AzData data, AzRecord main, AzTypeSpec spec) {
    final AzRecord? sub = data.subFor(main.id, spec.subTable);
    // 候选列里有些是「可空但 > 0」（当前估值、到期收入等），留空时库里是
    // NULL。旧写法只要 key 存在就返回 money()=0，会把有投入金额的记录显示成 ¥0。
    const List<String> keys = <String>[
      'current_value', 'remaining_principal', 'total_cost', 'installment_amount',
      'loan_amount', 'amount', 'invest_amount', 'income_amount',
      'confirmed_repaid', 'cost',
    ];
    if (sub != null) {
      for (final String k in keys) {
        if (_hasValue(sub.fields[k])) return sub.money(k);
      }
    }
    for (final String k in keys) {
      if (_hasValue(main.fields[k])) return main.money(k);
    }
    return 0;
  }

  /// 资产侧「当前值」：列表行、分组小计、首页合计与详情页 Hero 的唯一金额口径。
  ///
  /// 【按类型】A3 待还本金＝借出金额 − 已还本金；A4 / A5 当前市值＝实时价 / 净值 × 份额；
  /// A6 当前投入；A7 / A8 / A10 / A11 当前估值，未填回落成本；A9 当前数量 × 当前单价。
  /// A4 / A5 没有实时价 / 净值时返回 null（不拿成本价冒充市值），调用方显示「—」并按 0 计入合计。
  /// 负债侧不在此分派，仍走 [valueOf] 的剩余待还本金口径。
  /// A6 其他投资当前市值：投入 + 追加买入 + 已到账收益 − 卖出。A6 没有独立「提现」，卖出即资金离开。
  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】从记录表现算当前市值；页面展示与首页合计共用这一份公式。
  /// 【使用限制】纯内存只读；待到账收益（`pending`）不计入；结果夹到 0，不出现负市值。
  /// 【入参与结果】收共享账本 / 资产主表 id / A6 次表行；返回 double。
  /// 【异常与调用方处理】不抛异常；记录表缺行按 0 处理。
  static double otherInvestValueOf(AzData data, int assetId, AzRecord sub) {
    double invested = sub.money('invest_amount');
    double income = 0;
    double takenOut = 0;
    for (final AzRecord r
        in data.rowsOf('az_asset_other_invest_record')) {
      if (r.intOf('asset_id') != assetId) continue;
      final double amount = r.money('amount');
      switch (r.text('kind')) {
        case 'buy':
          invested += amount;
          break;
        case 'sell':
          takenOut += amount;
          break;
        case 'income':
          if (r.text('state') == 'received') income += amount;
          break;
        default:
          break;
      }
    }
    final double value = invested + income - takenOut;
    return value > 0 ? value : 0;
  }

  /// A6 卖出弹层的可卖出额度：比展示市值多算「已到期但尚未确认」的收益。
  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】卖出时服务会在同一事务里把已到期 `pending` 收益自动确认到账，故弹层阈值按确认后的结果现算，避免账面市值偏低而多弹一次确认。`syncIncomeIn` 不预排未来周期，库里不会出现未到期的 pending，本式与服务自动确认范围一致。
  /// 【使用限制】纯内存只读，只作为提示阈值，不是硬上限；超阈值仍走一次确认后放行；结果夹到 0。
  /// 【入参与结果】收共享账本 / 资产主表 id / A6 次表行；返回 double。
  /// 【异常与调用方处理】不抛异常；记录表缺行按 0 处理。
  static double otherInvestSellableOf(
    AzData data,
    int assetId,
    AzRecord sub,
  ) {
    double invested = sub.money('invest_amount');
    double income = 0;
    double takenOut = 0;
    for (final AzRecord r
        in data.rowsOf('az_asset_other_invest_record')) {
      if (r.intOf('asset_id') != assetId) continue;
      final double amount = r.money('amount');
      switch (r.text('kind')) {
        case 'buy':
          invested += amount;
          break;
        case 'sell':
          takenOut += amount;
          break;
        case 'income':
          income += amount;
          break;
        default:
          break;
      }
    }
    final double value = invested + income - takenOut;
    return value > 0 ? value : 0;
  }

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】按资产类型从次表现算当前值，纯内存派生，不写库。
  /// 【使用限制】只对 spec.side='asset' 分派；不 import service 层策略，避免层级倒置；返回值只用于展示与聚合。
  /// 【入参与结果】收 data / main / spec；返回 double?，null 表示当前值尚不可算。
  /// 【异常与调用方处理】不抛异常；次表缺失时回落 valueOf，非法数值按 0 处理。
  static double? assetCurrentValueOf(
    AzData data,
    AzRecord main,
    AzTypeSpec spec,
  ) {
    if (spec.side != 'asset') return valueOf(data, main, spec);
    final AzRecord? sub = data.subFor(main.id, spec.subTable);
    if (sub == null) return valueOf(data, main, spec);

    final AzRecord s = sub;
    double? positive(String key) {
      final Object? raw = s.fields[key];
      if (!_hasValue(raw)) return null;
      final double v = s.money(key);
      return v > 0 ? v : null;
    }

    switch (spec.code) {
      case 'A3':
        final double loanTotal = sub.money('amount');
        final double rest = loanTotal - sub.money('repaid_amount');
        return rest > 0 ? rest : 0;
      case 'A4':
        final double? price = positive('current_price');
        if (price == null) return null;
        final double stockQty = sub.money('total_quantity');
        return stockQty > 0 ? price * stockQty : 0;
      case 'A5':
        final double? nav = positive('current_nav');
        if (nav == null) return null;
        final double fundQty = sub.money('quantity');
        return fundQty > 0 ? nav * fundQty : 0;
      case 'A6':
        return otherInvestValueOf(data, main.id, sub);
      case 'A7':
        return positive('current_value') ??
            ((positive('purchase_amount') ?? 0) +
                (positive('renovation_amount') ?? 0));
      case 'A8':
        return positive('current_value') ?? positive('purchase_amount') ?? 0;
      case 'A9':
        final double? itemQty = positive('current_quantity');
        final double? itemUnit = positive('current_unit_price');
        if (itemQty != null && itemUnit != null) return itemQty * itemUnit;
        return positive('total_cost') ?? 0;
      case 'A10':
        return positive('current_value') ?? positive('invest_amount') ?? 0;
      case 'A11':
        return positive('current_value') ?? positive('cost') ?? 0;
      default:
        return valueOf(data, main, spec);
    }
  }

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】按 side（asset / liability）把主表行整理成类型组 → 具体类型 → 条目三级结构，供 home 页「按类型组分类整理」直接渲染。
  /// 【使用限制】只读；顺序取 AzSchema.groups，组内顺序取 members；未知类型编码的行会被跳过。
  /// 【入参与结果】收 data 与 side；返回 `List<AzGroupStat>`，调用方必须 await 之外无异步；空组也会返回（entryCount=0）。
  /// 【异常与调用方处理】不抛异常；调用方按 entryCount 渲染空态，不得假设每组都有数据。
  static List<AzGroupStat> groupStats(AzData data, String side) {
    final List<AzRecord> all =
        side == 'asset' ? data.assets : data.liabilities;
    final List<AzGroupStat> out = <AzGroupStat>[];
    for (final AzTypeGroup g in AzSchema.groups) {
      if (g.side != side) continue;
      final List<AzTypeBlock> blocks = <AzTypeBlock>[];
      int count = 0;
      double sum = 0;
      for (final AzTypeSpec spec in AzSchema.typesOfGroup(g.key)) {
        final List<AzRecord> rows = <AzRecord>[];
        double blockSum = 0;
        for (final AzRecord r in all) {
          final String code = side == 'asset'
              ? r.text('asset_class')
              : r.text('liability_type');
          if (code != spec.code) continue;
          rows.add(r);
          final double v = spec.side == 'asset'
              ? (assetCurrentValueOf(data, r, spec) ?? 0)
              : valueOf(data, r, spec);
          blockSum += v;
        }
        blocks.add(AzTypeBlock(spec: spec, rows: rows, total: blockSum));
        count += rows.length;
        sum += blockSum;
      }
      out.add(AzGroupStat(
        groupKey: g.key,
        label: g.label,
        side: side,
        typeBlocks: blocks,
        entryCount: count,
        total: sum,
      ));
    }
    return out;
  }

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】资产合计：按类型组汇总的资产侧金额之和（不接账户余额镜像，账户侧由看板单独聚合）。
  /// 【使用限制】只读；不含储蓄账户余额；不含浮动盈亏。
  /// 【入参与结果】收 AzData；返回 double。
  /// 【异常与调用方处理】不抛异常；非法金额按 0 计。
  static double assetsTotal(AzData data) => groupStats(data, 'asset')
      .fold<double>(0, (double p, AzGroupStat g) => p + g.total);

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】负债合计：只取贷款剩余本金与不挂卡分期剩余本金；挂卡分期（mount_creditcard_id 非空）只作明细、不进合计，避免与卡上欠款双计。
  /// 【使用限制】只读；信用卡账户「当前未还」由账户侧看板聚合，本方法不含它。
  /// 【入参与结果】收 AzData；返回 double。
  /// 【异常与调用方处理】不抛异常；次表缺行按 0 计。
  static double liabilitiesTotal(AzData data) {
    double sum = 0;
    for (final AzRecord main in data.liabilities) {
      final AzTypeSpec? spec = data.typOf(main);
      if (spec == null) continue;
      final AzRecord? sub = data.subFor(main.id, spec.subTable);
      if (sub == null) continue;
      if (main.text('liability_type') == '分期' &&
          sub.intOf('mount_creditcard_id') > 0) {
        continue; // 挂卡分期：与账户侧欠款是同一笔钱
      }
      sum += sub.money('remaining_principal');
    }
    return sum;
  }

  /// 【所属模块】database/ledger · 资债统计
  /// 【实现功能】净资产 = 资产合计 − 负债合计，仅作 home 页摘要数字。
  /// 【使用限制】只读；不是会计口径的全库净资产（不含账户余额），展示时必须标注「仅自登记资产」。
  /// 【入参与结果】收 AzData；返回 double，可为负。
  /// 【异常与调用方处理】不抛异常；负值由调用方按「倒欠」文案展示。
  static double netWorth(AzData data) => assetsTotal(data) - liabilitiesTotal(data);
}
