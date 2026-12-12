import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';

/// A4 / A5 历史交易区共用的归一化行与筛选口径。
/// 【所属模块】screens/ledger/asset_detail · 共享
/// 【实现功能】把买入 / 卖出 / 分红三类记录归一化成一行，供四筛选与按日期分组复用；股票与基金各自收集，共用这一套展示契约。
/// 【使用限制】不可变；不写库；不感知具体类型的次表列名。
/// 【入参与结果】构造收时间 / 类型 / 标题 / 副标题 / 金额文本 / 图标 / 方向；消费方只读。
/// 【异常与调用方处理】不抛异常。
class AzTradeRow {
  const AzTradeRow({
    required this.at,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.amountText,
    required this.icon,
    required this.positive,
  });

  final int at;
  final AzTradeKind kind;
  final String title;
  final String subtitle;
  final String amountText;
  final IconData icon;

  /// true 取入账语义色，false 取出账语义色。
  final bool positive;
}

/// 历史交易记录的三种业务类型；「新增录入」归入买入。
/// 【所属模块】screens/ledger/asset_detail · 共享
/// 【实现功能】供筛选标签与归一化行共同判定业务方向。
/// 【使用限制】只用于展示分类，不写库。
/// 【入参与结果】三值枚举；无入参。
/// 【异常与调用方处理】不抛异常。
enum AzTradeKind { buy, sell, rent, dividend }

/// 与账户明细页「出账 / 入账」同形态的筛选标签。
/// 【所属模块】screens/ledger/asset_detail · 共享
/// 【实现功能】A4 / A5 历史区共用四种筛选取值。
/// 【使用限制】只用于 UI 状态，不写库。
/// 【入参与结果】四值枚举；无入参。
/// 【异常与调用方处理】不抛异常。
enum AzTradeFilter { all, buy, sell, dividend }

String azTradeFilterLabel(AzTradeFilter f) => switch (f) {
      AzTradeFilter.all => '全部',
      AzTradeFilter.buy => '买入',
      AzTradeFilter.sell => '卖出',
      AzTradeFilter.dividend => '分红',
    };

IconData azTradeFilterIcon(AzTradeFilter f) => switch (f) {
      AzTradeFilter.all => AppIcons.ledger,
      AzTradeFilter.buy => AppIcons.add,
      AzTradeFilter.sell => AppIcons.transfer,
      AzTradeFilter.dividend => AppIcons.giftMoney,
    };

AzTradeKind? azTradeFilterKind(AzTradeFilter f) => switch (f) {
      AzTradeFilter.all => null,
      AzTradeFilter.buy => AzTradeKind.buy,
      AzTradeFilter.sell => AzTradeKind.sell,
      AzTradeFilter.dividend => AzTradeKind.dividend,
    };

String azTradeEmptyText(AzTradeFilter f) => switch (f) {
      AzTradeFilter.all => '暂无交易记录',
      AzTradeFilter.buy => '暂无买入记录',
      AzTradeFilter.sell => '暂无卖出记录',
      AzTradeFilter.dividend => '暂无分红记录',
    };

int azTradeCount(List<AzTradeRow> rows, AzTradeFilter f) {
  final AzTradeKind? kind = azTradeFilterKind(f);
  if (kind == null) return rows.length;
  return rows.where((AzTradeRow r) => r.kind == kind).length;
}

/// 按交易日期分组，复用账户明细页的 AppLedgerList 形态。
/// 【所属模块】screens/ledger/asset_detail · 共享
/// 【实现功能】把归一化交易行按 YYYY-MM-DD 分组；无日期归入「未标日期」。
/// 【使用限制】只读；入参须已按时间倒序。
/// 【入参与结果】收 List<AzTradeRow>；返回 List<AppLedgerGroupData>。
/// 【异常与调用方处理】不抛异常。
List<AppLedgerGroupData> azTradeGroups(List<AzTradeRow> rows) {
  final Map<String, List<AppLedgerRowData>> grouped =
      <String, List<AppLedgerRowData>>{};
  for (final AzTradeRow r in rows) {
    final String label = azDateLabel(r.at).isEmpty ? '未标日期' : azDateLabel(r.at);
    grouped.putIfAbsent(label, () => <AppLedgerRowData>[]).add(
          AppLedgerRowData(
            title: r.title,
            subtitle: r.subtitle,
            amountText: r.amountText,
            icon: r.icon,
            positive: r.positive,
          ),
        );
  }
  return <AppLedgerGroupData>[
    for (final MapEntry<String, List<AppLedgerRowData>> e in grouped.entries)
      AppLedgerGroupData(dateLabel: e.key, rows: e.value),
  ];
}

String azQtyText(double v) =>
    v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

String azDateLabel(int ms) {
  if (ms <= 0) return '';
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// 从内存快照算「本次最多可卖多少份」：与事务内服务用同一个纯函数。
/// 老数据没有买入批次时补一条虚拟批次（不写库），让可卖份额 = 持有份额。
/// 【所属模块】screens/ledger/asset_detail · 共享
/// 【实现功能】组装 AzFundBatchView 列表并调用服务的 azFundSellableOf，供 A5 卖出弹层提示上限。
/// 【使用限制】只读；不写库；批次按 id 升序。
/// 【入参与结果】收 data / assetId / 次表记录；返回 AzFundSellable。
/// 【异常与调用方处理】不抛异常；缺列按 0 处理。
AzFundSellable azFundSellableFromData(
    AzData data, int assetId, AzRecord sub) {
  final Map<int, double> soldByBuy = <int, double>{};
  for (final AzRecord r in data.rowsOf('az_asset_fund_sell_fill')) {
    if (r.intOf('asset_id') != assetId) continue;
    final int buyId = r.intOf('buy_id');
    soldByBuy[buyId] = (soldByBuy[buyId] ?? 0) + r.money('quantity');
  }
  final List<AzFundBatchView> batches = <AzFundBatchView>[];
  for (final AzRecord r in data.rowsOf('az_asset_fund_buy')) {
    if (r.intOf('asset_id') != assetId) continue;
    batches.add(AzFundBatchView(
      id: r.id,
      nav: r.money('buy_nav'),
      quantity: r.money('buy_quantity'),
      feeRate: r.money('buy_fee_rate'),
      createdAt: r.intOf('created_at'),
      sold: soldByBuy[r.id] ?? 0,
    ));
  }
  batches.sort((AzFundBatchView a, AzFundBatchView b) => a.id.compareTo(b.id));
  if (batches.isEmpty && sub.money('quantity') > 0) {
    batches.add(AzFundBatchView(
      id: -1,
      nav: sub.money('cost_nav'),
      quantity: sub.money('quantity'),
      feeRate: 0,
      createdAt: sub.intOf('created_at'),
      sold: 0,
    ));
  }
  return azFundSellableOf(
    batches: batches,
    hasLock: sub.intOf('has_lock_period') == 1,
    lockValue: sub.money('lock_value'),
    lockUnit: sub.text('lock_unit'),
    now: DateTime.now(),
  );
}
