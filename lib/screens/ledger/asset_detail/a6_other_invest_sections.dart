import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart' show AppFilterChip;
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_math.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money_format.dart';

/// A6 历史记录的五种业务类型。
/// 【所属模块】screens/ledger/asset_detail · A6
/// 【实现功能】买入 / 卖出 / 提现 / 收益按 kind 归类，供五枚筛选标签与归一化行复用。
/// 【使用限制】只用于展示分类；与记录表 kind 的英文值一一对应。
/// 【入参与结果】五值枚举；无入参。
/// 【异常与调用方处理】不抛异常。
enum AzA6Kind { buy, sell, withdraw, income }

/// A6 历史区筛选标签。
/// 【所属模块】screens/ledger/asset_detail · A6
/// 【实现功能】全部 / 买入 / 卖出 / 提现 / 收益五种筛选取值。
/// 【使用限制】只用于 UI 状态，不写库。
/// 【入参与结果】五值枚举；无入参。
/// 【异常与调用方处理】不抛异常。
enum AzA6Filter { all, buy, sell, withdraw, income }

AzA6Kind? _kindOf(String kind) => switch (kind) {
      'buy' => AzA6Kind.buy,
      'sell' => AzA6Kind.sell,
      'withdraw' => AzA6Kind.withdraw,
      'income' => AzA6Kind.income,
      _ => null,
    };

String _filterLabel(AzA6Filter f) => switch (f) {
      AzA6Filter.all => '全部',
      AzA6Filter.buy => '买入',
      AzA6Filter.sell => '卖出',
      AzA6Filter.withdraw => '提现',
      AzA6Filter.income => '收益',
    };

IconData _filterIcon(AzA6Filter f) => switch (f) {
      AzA6Filter.all => AppIcons.ledger,
      AzA6Filter.buy => AppIcons.add,
      AzA6Filter.sell => AppIcons.transfer,
      AzA6Filter.withdraw => AppIcons.exportData,
      AzA6Filter.income => AppIcons.giftMoney,
    };

String _emptyText(AzA6Filter f) => switch (f) {
      AzA6Filter.all => '暂无交易记录',
      AzA6Filter.buy => '暂无买入记录',
      AzA6Filter.sell => '暂无卖出记录',
      AzA6Filter.withdraw => '暂无提现记录',
      AzA6Filter.income => '暂无收益记录',
    };

/// 一条 A6 记录的归一化展示行。
/// 【所属模块】screens/ledger/asset_detail · A6
/// 【实现功能】把四类记录统一成日期、标题、副标题、金额与方向，供筛选与分组。
/// 【使用限制】不可变；不写库。
/// 【入参与结果】构造收时间 / 类型 / 标题 / 副标题 / 金额文本 / 图标 / 方向 / 记录 id / 是否待到账。
/// 【异常与调用方处理】不抛异常。
class AzA6Row {
  const AzA6Row({
    required this.at,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.amountText,
    required this.icon,
    required this.positive,
    required this.recordId,
    this.pending = false,
  });

  final int at;
  final AzA6Kind kind;
  final String title;
  final String subtitle;
  final String amountText;
  final IconData icon;
  final bool positive;
  final int recordId;
  final bool pending;
}

List<AzA6Row> _collectRows(AzData data, int assetId) {
  final List<AzA6Row> rows = <AzA6Row>[];
  for (final AzRecord r
      in data.rowsOf('az_asset_other_invest_record')) {
    if (r.intOf('asset_id') != assetId) continue;
    final AzA6Kind? kind = _kindOf(r.text('kind'));
    if (kind == null) continue;
    final double amount = r.money('amount');
    final String period = r.text('period');
    final bool pending =
        kind == AzA6Kind.income && r.text('state') == 'pending';
    final String stateText = pending ? '待到账' : '已到账';
    rows.add(switch (kind) {
      AzA6Kind.buy => AzA6Row(
          at: r.intOf('occurred_at'),
          kind: kind,
          title: '买入 · ${MoneyFormat.yuan(amount)}',
          subtitle: '追加投入',
          amountText: '−${MoneyFormat.yuan(amount)}',
          icon: AppIcons.add,
          positive: false,
          recordId: r.id,
        ),
      AzA6Kind.sell => AzA6Row(
          at: r.intOf('occurred_at'),
          kind: kind,
          title: '卖出 · ${MoneyFormat.yuan(amount)}',
          subtitle: '资金已到账',
          amountText: '+${MoneyFormat.yuan(amount)}',
          icon: AppIcons.transfer,
          positive: true,
          recordId: r.id,
        ),
      AzA6Kind.withdraw => AzA6Row(
          at: r.intOf('occurred_at'),
          kind: kind,
          title: '提现 · ${MoneyFormat.yuan(amount)}',
          subtitle: '资金已到账',
          amountText: '+${MoneyFormat.yuan(amount)}',
          icon: AppIcons.exportData,
          positive: true,
          recordId: r.id,
        ),
      AzA6Kind.income => AzA6Row(
          at: r.intOf('occurred_at'),
          kind: kind,
          title: '收益 · ${MoneyFormat.yuan(amount)}',
          subtitle: period.isEmpty ? stateText : '$period · $stateText',
          amountText: '+${MoneyFormat.yuan(amount)}',
          icon: AppIcons.giftMoney,
          positive: true,
          recordId: r.id,
          pending: pending,
        ),
    });
  }
  rows.sort((AzA6Row a, AzA6Row b) => b.at.compareTo(a.at));
  return rows;
}

List<AppLedgerGroupData> _groups(List<AzA6Row> rows) {
  final Map<String, List<AppLedgerRowData>> grouped =
      <String, List<AppLedgerRowData>>{};
  for (final AzA6Row r in rows) {
    final String label =
        azDateLabel(r.at).isEmpty ? '未标日期' : azDateLabel(r.at);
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

int _count(List<AzA6Row> rows, AzA6Filter f) => switch (f) {
      AzA6Filter.all => rows.length,
      AzA6Filter.buy =>
        rows.where((AzA6Row r) => r.kind == AzA6Kind.buy).length,
      AzA6Filter.sell =>
        rows.where((AzA6Row r) => r.kind == AzA6Kind.sell).length,
      AzA6Filter.withdraw =>
        rows.where((AzA6Row r) => r.kind == AzA6Kind.withdraw).length,
      AzA6Filter.income =>
        rows.where((AzA6Row r) => r.kind == AzA6Kind.income).length,
    };

/// A6 历史交易记录：五枚筛选标签 + 分组流水列表，与账户明细页同形态。
/// 【所属模块】screens/ledger/asset_detail · A6
/// 【实现功能】按 全部 / 买入 / 卖出 / 提现 / 收益 筛选，标签带条数；按日期倒序分组展示。
/// 【使用限制】纯展示；筛选状态只在本组件内，不写库。
/// 【入参与结果】构造收共享账本与资产 id；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzA6History extends StatefulWidget {
  const AzA6History({required this.data, required this.assetId});

  final AzData data;
  final int assetId;

  @override
  State<AzA6History> createState() => _AzA6HistoryState();
}

class _AzA6HistoryState extends State<AzA6History> {
  AzA6Filter _filter = AzA6Filter.all;

  @override
  Widget build(BuildContext context) {
    final List<AzA6Row> rows =
        _collectRows(widget.data, widget.assetId);
    final List<AzA6Row> visible = switch (_filter) {
      AzA6Filter.all => rows,
      AzA6Filter.buy => rows
          .where((AzA6Row r) => r.kind == AzA6Kind.buy)
          .toList(growable: false),
      AzA6Filter.sell => rows
          .where((AzA6Row r) => r.kind == AzA6Kind.sell)
          .toList(growable: false),
      AzA6Filter.withdraw => rows
          .where((AzA6Row r) => r.kind == AzA6Kind.withdraw)
          .toList(growable: false),
      AzA6Filter.income => rows
          .where((AzA6Row r) => r.kind == AzA6Kind.income)
          .toList(growable: false),
    };
    return AppFunctionSection(
      title: '历史交易记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < AzA6Filter.values.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: AppSpacingSpec.gapXs),
                    AppFilterChip(
                      icon: _filterIcon(AzA6Filter.values[i]),
                      label: _filterLabel(AzA6Filter.values[i]),
                      count: _count(rows, AzA6Filter.values[i]),
                      selected: _filter == AzA6Filter.values[i],
                      onSelected: () => setState(
                        () => _filter = AzA6Filter.values[i],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacingSpec.gapMd),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text(
                  _emptyText(_filter),
                  style: context.appText.caption,
                  textAlign: TextAlign.center,
                ),
              )
            else
              AppLedgerList(groups: _groups(visible)),
          ],
        ),
      ),
    );
  }
}

/// A6 其他投资专属区块序列：持仓概览 → 待到账收益 → 历史交易记录。
/// 【所属模块】screens/ledger/asset_detail · A6
/// 【实现功能】按契约交出三段内容；收益确认动作由骨架注入回调，本文件不读 Provider、不写库。
/// 【使用限制】只在 asset_class='A6' 时由注册表返回；sub 为空时返回空列表。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 List<Widget>。
/// 【异常与调用方处理】不抛异常；缺次表不渲染。
class AzA6AssetSections extends AzAssetDetailSections {
  const AzA6AssetSections();

  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    if (sub == null) return const <Widget>[];
    final double base = sub.money('invest_amount');
    double bought = 0;
    double sold = 0;
    double withdrawn = 0;
    double income = 0;
    final List<AzRecord> pending = <AzRecord>[];
    for (final AzRecord r
        in ctx.data.rowsOf('az_asset_other_invest_record')) {
      if (r.intOf('asset_id') != ctx.assetId) continue;
      final double a = r.money('amount');
      switch (r.text('kind')) {
        case 'buy':
          bought += a;
          break;
        case 'sell':
          sold += a;
          break;
        case 'withdraw':
          withdrawn += a;
          break;
        case 'income':
          if (r.text('state') == 'received') {
            income += a;
          } else if (r.text('state') == 'pending') {
            pending.add(r);
          }
          break;
        default:
          break;
      }
    }
    final double current =
        AzMath.otherInvestValueOf(ctx.data, ctx.assetId, sub);
    return <Widget>[
      AppFunctionSection(
        title: '持仓概览',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
          child: AppInfoGrid(items: <AppInfoItem>[
            AppInfoItem(
                label: '投入金额',
                value: MoneyFormat.yuan(base + bought)),
            AppInfoItem(
                label: '累计收益', value: MoneyFormat.yuan(income)),
            AppInfoItem(
                label: '累计提现',
                value: MoneyFormat.yuan(sold + withdrawn)),
            AppInfoItem(
                label: '当前市值', value: MoneyFormat.yuan(current)),
          ]),
        ),
      ),
      if (pending.isNotEmpty && ctx.onConfirmIncome != null)
        AppFunctionSection(
          title: '待到账收益',
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final AzRecord r in pending)
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${r.text('period')} · '
                          '${MoneyFormat.yuan(r.money('amount'))}',
                          style: context.appText.body,
                        ),
                      ),
                      TextButton(
                        onPressed: () => unawaited(
                            ctx.onConfirmIncome!.call(r.id)),
                        child: const Text('确认到账'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      AzA6History(data: ctx.data, assetId: ctx.assetId),
    ];
  }
}
