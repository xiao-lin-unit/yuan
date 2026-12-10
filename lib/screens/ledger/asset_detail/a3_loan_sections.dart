import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/service/ledger/az_fund_trade_service.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_context.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_sections.dart';
import 'package:yuan/screens/ledger/asset_detail/az_asset_detail_shared.dart';

// ── A3 借出的钱专属展示 ─────────────────────────────────────────────
//
// 确认收回 = 已还本金 + 累计已收利息；待还本金 = 借出金额 − 已还本金。
// 坏账时总收益改按「确认收回 − 借出金额」，可为负，由服务写回主表。

const Map<String, String> _kLoanStateLabels = <String, String>{
  'normal': '正常',
  'partial': '部分收回',
  'collected': '已收回',
  'bad': '可能收不回',
  'inactive': '未生效',
  'pending': '待还',
  'paid': '已还',
  'cancelled': '已取消',
};

List<AzRecord> _loanRows(AzData data, String table, int assetId) {
  final List<AzRecord> rows = <AzRecord>[];
  for (final AzRecord r in data.rowsOf(table)) {
    if (r.intOf('asset_id') == assetId) rows.add(r);
  }
  return rows;
}

/// A3 收回概览：借出、已还、待还、确认收回、累计已收利息、状态与下期应计利息。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从共享账本现算 A3 收回进度，全部只读，不写库。
/// 【使用限制】只用于 A3；未付月息按周期字符串升序取第一条作「下期」。
/// 【入参与结果】构造收 data / assetId / 次表记录；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常；缺列按 0 处理。
class AzLoanOverview extends StatelessWidget {
  const AzLoanOverview({
    required this.data,
    required this.assetId,
    required this.sub,
  });

  final AzData data;
  final int assetId;
  final AzRecord sub;

  @override
  Widget build(BuildContext context) {
    final double amount = sub.money('amount');
    final double repaid = sub.money('repaid_amount');
    final double confirmed = sub.money('confirmed_repaid');
    final double remaining0 = amount - repaid;
    final double remaining = remaining0 > 0 ? remaining0 : 0;
    final List<AzRecord> unpaid = _loanRows(
            data, 'az_asset_loan_interest', assetId)
        .where((AzRecord r) =>
            r.text('state') == 'inactive' || r.text('state') == 'pending')
        .toList(growable: false)
      ..sort((AzRecord a, AzRecord b) =>
          a.text('period').compareTo(b.text('period')));
    final double nextInterest = unpaid.fold<double>(
        0.0, (double sum, AzRecord r) => sum + r.money('amount'));
    return AppFunctionSection(
      title: '收回概览',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: AppInfoGrid(items: <AppInfoItem>[
          AppInfoItem(label: '借出金额', value: MoneyFormat.yuan(amount)),
          AppInfoItem(label: '已还本金', value: MoneyFormat.yuan(repaid)),
          AppInfoItem(label: '待还本金', value: MoneyFormat.yuan(remaining)),
          AppInfoItem(label: '确认收回', value: MoneyFormat.yuan(confirmed)),
          AppInfoItem(
              label: '累计已收利息',
              value: MoneyFormat.yuan(confirmed - repaid)),
          AppInfoItem(
            label: '回收状态',
            value: _kLoanStateLabels[sub.text('repay_state')] ?? '正常',
          ),
          AppInfoItem(
            label: '下期应计利息',
            value: unpaid.isEmpty
                ? '—'
                : '${MoneyFormat.yuan(nextInterest)} · ${unpaid.first.text('period')}',
          ),
        ]),
      ),
    );
  }
}

/// A3 月息记录：按周期倒序列出每期应计利息与状态，不展示内部清偿分摊。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从 az_asset_loan_interest 现算展示，空态给一句占位。
/// 【使用限制】只读；往期金额已在生成时算定，页面不重算。
/// 【入参与结果】构造收 data / assetId；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzLoanInterestHistory extends StatelessWidget {
  const AzLoanInterestHistory({required this.data, required this.assetId});

  final AzData data;
  final int assetId;

  @override
  Widget build(BuildContext context) {
    final List<AzRecord> rows =
        _loanRows(data, 'az_asset_loan_interest', assetId)
          ..sort((AzRecord a, AzRecord b) =>
              b.text('period').compareTo(a.text('period')));
    return AppFunctionSection(
      title: '月息记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text('暂无月息记录', style: context.appText.caption),
              )
            : AppInfoGrid(items: <AppInfoItem>[
                for (final AzRecord r in rows)
                  AppInfoItem(
                    label: '${r.text('period')} 月息',
                    value: '${MoneyFormat.yuan(r.money('amount'))} · '
                        '${_kLoanStateLabels[r.text('state')] ?? r.text('state')}',
                  ),
              ]),
      ),
    );
  }
}

/// A3 收回记录：按实际收回日期倒序分组，与账户明细页同一套流水列表形态。
/// 【所属模块】screens/ledger · 详情
/// 【实现功能】从 az_asset_loan_repay 现算展示，区分还本金 / 还本息与本金 / 利息拆分。
/// 【使用限制】只读；金额由服务在写入时算定，页面只格式化。
/// 【入参与结果】构造收 data / assetId；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzLoanRepayHistory extends StatelessWidget {
  const AzLoanRepayHistory({required this.data, required this.assetId});

  final AzData data;
  final int assetId;

  @override
  Widget build(BuildContext context) {
    final List<AzRecord> rows = _loanRows(data, 'az_asset_loan_repay', assetId)
      ..sort((AzRecord a, AzRecord b) =>
          b.intOf('repaid_at').compareTo(a.intOf('repaid_at')));
    final Map<String, List<AppLedgerRowData>> grouped =
        <String, List<AppLedgerRowData>>{};
    for (final AzRecord r in rows) {
      final double principal = r.money('principal_part');
      final double interest = r.money('interest_part');
      final String note = r.text('note');
      final String label =
          azDateLabel(r.intOf('repaid_at')).isEmpty ? '未标日期' : azDateLabel(r.intOf('repaid_at'));
      grouped.putIfAbsent(label, () => <AppLedgerRowData>[]).add(
            AppLedgerRowData(
              title: r.text('method'),
              subtitle: '本金 ${MoneyFormat.yuan(principal)} · '
                  '利息 ${MoneyFormat.yuan(interest)}'
                  '${note.isEmpty ? '' : ' · $note'}',
              amountText: '+${MoneyFormat.yuan(principal + interest)}',
              icon: AppIcons.repay,
              positive: true,
            ),
          );
    }
    return AppFunctionSection(
      title: '收回记录',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpacingSpec.gapLg),
                child: Text('暂无收回记录', style: context.appText.caption),
              )
            : AppLedgerList(groups: <AppLedgerGroupData>[
                for (final MapEntry<String, List<AppLedgerRowData>> e
                    in grouped.entries)
                  AppLedgerGroupData(dateLabel: e.key, rows: e.value),
              ]),
      ),
    );
  }
}

/// A3 借出的钱专属区块序列：收回概览 → 月息记录 → 收回记录。
/// 【所属模块】screens/ledger/asset_detail · A3
/// 【实现功能】按 AzAssetDetailSections 契约交出三段内容；全部只读，不读 Provider、不写库。
/// 【使用限制】只在 asset_class='A3' 时由注册表返回；sub 为空时返回空列表，由骨架兜底。
/// 【入参与结果】收 context / AzAssetDetailContext；返回 List<Widget>。
/// 【异常与调用方处理】不抛异常；缺次表不渲染。
class AzLoanAssetSections extends AzAssetDetailSections {
  const AzLoanAssetSections();

  @override
  List<Widget> build(BuildContext context, AzAssetDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    if (sub == null) return const <Widget>[];
    return <Widget>[
      AzLoanOverview(data: ctx.data, assetId: ctx.assetId, sub: sub),
      AzLoanInterestHistory(data: ctx.data, assetId: ctx.assetId),
      AzLoanRepayHistory(data: ctx.data, assetId: ctx.assetId),
    ];
  }
}
