import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_context.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_shared.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money.dart';
import 'package:yuan/utils/money_format.dart';

/// 分期（subTable = az_liability_installment）的详情页区块。
/// 【所属模块】screens/ledger/liability_detail · 分期
/// 【实现功能】声明还款计划表名，并交出「历史还款」段：累计口径与逐笔已还记录都从共享账本现算；两段区块复用共享基类。
/// 【使用限制】只由 AzLiabilityDetailRegistry 在 code='分期' 时返回；不写库、不补登历史流水。
/// 【入参与结果】无入参；planTable 返回 az_liability_installment_repay；buildRepayHistoryBlock 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常；无记录时降级为空态文案。
class AzInstallmentLiabilitySections extends AzLiabilitySectionsBase {
  const AzInstallmentLiabilitySections();

  @override
  String get planTable => 'az_liability_installment_repay';

  @override
  bool get isInstallment => true;

  @override
  Widget? buildRepayHistoryBlock(
          BuildContext context, AzLiabilityDetailContext ctx) =>
      AzInstallmentRepayHistory(ctx: ctx);
}

const Map<String, String> _kSettleRuleLabels = <String, String>{
  'waive_unbilled': '免收未出账手续费',
  'charge_all_remaining': '收齐剩余各期手续费',
  'charge_one_more': '只加收一期手续费',
  'ratio_of_remaining': '按剩余本金比例收',
  'extra_service_fee': '另收一笔服务费',
};

/// 分期累计还款口径，从已还附表行现算，与贷款侧同一套整数分口径。
/// 【所属模块】screens/ledger/liability_detail · 分期
/// 【实现功能】读还款附表 paid 行，算出累计实还额与累计已还本金；不含 cancelled / pending / overdue 行。
/// 【使用限制】纯内存只读派生；不写库、不重算 total_loss；不用 double 累加，避免详情页累计与主表总亏损差一分。
/// 【入参与结果】收 AzLiabilityDetailContext；返回 `Map<String, double>`（repaidTotal / repaidPrincipal）。
/// 【异常与调用方处理】不抛异常；无已还记录时返回 0。
Map<String, double> azInstallmentRepayTotals(AzLiabilityDetailContext ctx) {
  int repaidTotalCents = 0;
  int repaidPrincipalCents = 0;
  for (final AzRecord r in ctx.data.rowsOf('az_liability_installment_repay')) {
    if (r.intOf('liability_id') != ctx.liabilityId) continue;
    if (r.text('state') != 'paid') continue;
    repaidTotalCents += Money.centsOfText(r.text('repaid_amount'));
    repaidPrincipalCents += Money.centsOfText(r.text('principal_part'));
  }
  return <String, double>{
    'repaidTotal': Money.toYuan(repaidTotalCents),
    'repaidPrincipal': Money.toYuan(repaidPrincipalCents),
  };
}

/// 分期历史还款行归一化并按日期倒序分组，复用账户明细页的 AppLedgerList 形态。
/// 【所属模块】screens/ledger/liability_detail · 分期
/// 【实现功能】从已还附表行生成逐笔记录；提前还清那笔带出结清规则中文标签；cancelled / pending 不作记录。
/// 【使用限制】纯内存派生；入参只读；不写库、不冒充账户流水。
/// 【入参与结果】收 AzLiabilityDetailContext；返回 `List<AppLedgerGroupData>`。
/// 【异常与调用方处理】不抛异常。
List<AppLedgerGroupData> azInstallmentRepayGroups(
    AzLiabilityDetailContext ctx) {
  final List<_InstallmentRepayLine> lines = <_InstallmentRepayLine>[];
  for (final AzRecord r in ctx.data.rowsOf('az_liability_installment_repay')) {
    if (r.intOf('liability_id') != ctx.liabilityId) continue;
    if (r.text('state') != 'paid') continue;
    final double amount = r.money('repaid_amount');
    final int term = r.intOf('term_no');
    final String rule = r.text('settle_rule');
    final String title = rule.isNotEmpty
        ? '提前还清 · 实还 ${MoneyFormat.yuan(amount)}'
        : '第 $term 期 · 实还 ${MoneyFormat.yuan(amount)}';
    final String subtitle = '本金 ${MoneyFormat.yuan(r.money('principal_part'))}'
            ' · 利息 ${MoneyFormat.yuan(r.money('interest_part'))}'
            ' · 费用 ${MoneyFormat.yuan(r.money('fee') + r.money('penalty_amount'))}' +
        (rule.isNotEmpty ? ' · ${_kSettleRuleLabels[rule] ?? rule}' : '');
    lines.add(_InstallmentRepayLine(
      date: azLiabilityDateLabel(r.intOf('repaid_at')),
      data: AppLedgerRowData(
        title: title,
        subtitle: subtitle,
        amountText: '−${MoneyFormat.yuan(amount)}',
        icon: AppIcons.repay,
        positive: false,
      ),
      at: r.intOf('repaid_at'),
    ));
  }
  lines.sort((_InstallmentRepayLine a, _InstallmentRepayLine b) =>
      b.at.compareTo(a.at));
  final Map<String, List<AppLedgerRowData>> grouped =
      <String, List<AppLedgerRowData>>{};
  for (final _InstallmentRepayLine line in lines) {
    grouped.putIfAbsent(line.date, () => <AppLedgerRowData>[]).add(line.data);
  }
  return <AppLedgerGroupData>[
    for (final MapEntry<String, List<AppLedgerRowData>> e in grouped.entries)
      AppLedgerGroupData(dateLabel: e.key, rows: e.value),
  ];
}

class _InstallmentRepayLine {
  const _InstallmentRepayLine(
      {required this.date, required this.data, required this.at});

  final String date;
  final AppLedgerRowData data;
  final int at;
}

/// 分期详情页「历史还款」区块：累计口径 + 逐笔已还记录。
/// 【所属模块】screens/ledger/liability_detail · 分期
/// 【实现功能】把 azInstallmentRepayTotals 与 azInstallmentRepayGroups 的现算结果铺成一段；无记录时给空态文案。
/// 【使用限制】纯展示；不写库、不刷新快照；区块级留白由骨架统一插入。
/// 【入参与结果】构造收 AzLiabilityDetailContext；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzInstallmentRepayHistory extends StatelessWidget {
  const AzInstallmentRepayHistory({super.key, required this.ctx});

  final AzLiabilityDetailContext ctx;

  @override
  Widget build(BuildContext context) {
    final Map<String, double> totals = azInstallmentRepayTotals(ctx);
    final List<AppLedgerGroupData> groups = azInstallmentRepayGroups(ctx);
    return AppFunctionSection(
      title: '历史还款',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppInfoGrid(items: <AppInfoItem>[
              AppInfoItem(
                  label: '累计实还',
                  value: MoneyFormat.yuan(totals['repaidTotal'] ?? 0)),
              AppInfoItem(
                  label: '累计已还本金',
                  value: MoneyFormat.yuan(totals['repaidPrincipal'] ?? 0)),
              AppInfoItem(
                  label: '已还期数',
                  value: '${ctx.sub?.intOf('paid_terms') ?? 0} 期'),
              AppInfoItem(
                  label: '总亏损',
                  value: MoneyFormat.yuan(ctx.row.money('total_loss'))),
            ]),
            const SizedBox(height: AppSpacingSpec.gapMd),
            if (groups.isEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapLg),
                child: Text('暂无历史还款记录',
                    style: context.appText.caption, textAlign: TextAlign.center),
              )
            else
              AppLedgerList(groups: groups),
          ],
        ),
      ),
    );
  }
}
