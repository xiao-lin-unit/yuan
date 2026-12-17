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

/// 贷款（subTable = az_liability_loan）的详情页区块。
/// 【所属模块】screens/ledger/liability_detail · 贷款
/// 【实现功能】声明还款计划表名，并交出「历史还款」段：累计口径与逐笔已还记录都从共享账本现算；两段区块复用共享基类。
/// 【使用限制】只由 AzLiabilityDetailRegistry 在 code='贷款' 时返回；不写库、不补登历史流水。
/// 【入参与结果】无入参；planTable 返回 az_liability_loan_repay；buildRepayHistoryBlock 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常；无记录时降级为空态文案。
class AzLoanLiabilitySections extends AzLiabilitySectionsBase {
  const AzLoanLiabilitySections();

  @override
  String get planTable => 'az_liability_loan_repay';

  @override
  Widget? buildRepayHistoryBlock(
          BuildContext context, AzLiabilityDetailContext ctx) =>
      AzLoanRepayHistory(ctx: ctx);
}

/// 贷款累计还款口径，从期初快照 + 已还附表行现算，与主表 total_loss 同源。
/// 【所属模块】screens/ledger/liability_detail · 贷款
/// 【实现功能】读次表 opening_* 三列与还款附表 paid 行，算出累计实还额、累计已还本金与上线前已还期数。
/// 【使用限制】纯内存只读派生；不写库、不重算 total_loss；与 AzLiabilityService.recomputeTotalLossIn 同一整数分口径，不用 double 累加，避免详情页累计与主表总亏损差一分。
/// 【入参与结果】收 AzLiabilityDetailContext；返回 `Map<String, double>`（repaidTotal / repaidPrincipal / openingTerms）。
/// 【异常与调用方处理】不抛异常；缺次表或无已还记录时返回期初值。
Map<String, double> azLoanRepayTotals(AzLiabilityDetailContext ctx) {
  final AzRecord? sub = ctx.sub;
  // 与 recomputeTotalLossIn 同一套整数分：库里金额列都是 TEXT 十进制字符串。
  int repaidTotalCents =
      sub == null ? 0 : Money.centsOfText(sub.text('opening_repaid_total'));
  int repaidPrincipalCents =
      sub == null ? 0 : Money.centsOfText(sub.text('opening_repaid_principal'));
  for (final AzRecord r in ctx.data.rowsOf('az_liability_loan_repay')) {
    if (r.intOf('liability_id') != ctx.liabilityId) continue;
    if (r.text('state') != 'paid') continue;
    repaidTotalCents += Money.centsOfText(r.text('repaid_amount'));
    repaidPrincipalCents += Money.centsOfText(r.text('principal_part'));
  }
  return <String, double>{
    'repaidTotal': Money.toYuan(repaidTotalCents),
    'repaidPrincipal': Money.toYuan(repaidPrincipalCents),
    'openingTerms': (sub?.intOf('opening_paid_terms') ?? 0).toDouble(),
  };
}

/// 历史还款行归一化并按日期倒序分组，复用账户明细页的 AppLedgerList 形态。
/// 【所属模块】screens/ledger/liability_detail · 贷款
/// 【实现功能】从已还 / 已撤回附表行生成逐笔记录；已撤回行只作留痕展示、不计入累计；有期初已还时补一条只读「上线前」汇总行（不写库、不冒充流水）。
/// 【使用限制】纯内存派生；入参只读；期初行只作展示。
/// 【入参与结果】收 AzLiabilityDetailContext；返回 `List<AppLedgerGroupData>`。
/// 【异常与调用方处理】不抛异常。
List<AppLedgerGroupData> azLoanRepayGroups(AzLiabilityDetailContext ctx) {
  final List<_RepayLine> lines = <_RepayLine>[];
  for (final AzRecord r in ctx.data.rowsOf('az_liability_loan_repay')) {
    if (r.intOf('liability_id') != ctx.liabilityId) continue;
    final String state = r.text('state');
    if (state != 'paid' && state != 'withdrawn') continue;
    final bool withdrawn = state == 'withdrawn';
    final double amount = r.money('repaid_amount');
    final int term = r.intOf('term_no');
    final String title = (term > 0
            ? '第 $term 期 · 实还 ${MoneyFormat.yuan(amount)}'
            : '提前还款 · 实还 ${MoneyFormat.yuan(amount)}') +
        (withdrawn ? '（已撤回）' : '');
    final String subtitle = withdrawn
        ? '已撤回，不计入累计'
        : '本金 ${MoneyFormat.yuan(r.money('principal_part'))}'
            ' · 利息 ${MoneyFormat.yuan(r.money('interest_part'))}'
            ' · 费用 ${MoneyFormat.yuan(r.money('fee') + r.money('penalty_amount'))}';
    lines.add(_RepayLine(
      date: azLiabilityDateLabel(r.intOf('repaid_at')),
      data: AppLedgerRowData(
        title: title,
        subtitle: subtitle,
        amountText: '−${MoneyFormat.yuan(amount)}',
        icon: withdrawn ? AppIcons.refresh : AppIcons.repay,
        positive: false,
      ),
      at: r.intOf('repaid_at'),
    ));
  }
  final AzRecord? sub = ctx.sub;
  final double openingTotal = sub?.money('opening_repaid_total') ?? 0;
  if (openingTotal > 0) {
    lines.add(_RepayLine(
      date: '上线前',
      data: AppLedgerRowData(
        title: '上线前已还 ${sub!.intOf('opening_paid_terms')} 期 · ${MoneyFormat.yuan(openingTotal)}',
        subtitle: '其中本金 ${MoneyFormat.yuan(sub.money('opening_repaid_principal'))}（期初快照，不补登逐笔流水）',
        amountText: '−${MoneyFormat.yuan(openingTotal)}',
        icon: AppIcons.repay,
        positive: false,
      ),
      at: 0,
    ));
  }
  lines.sort((_RepayLine a, _RepayLine b) => b.at.compareTo(a.at));
  final Map<String, List<AppLedgerRowData>> grouped =
      <String, List<AppLedgerRowData>>{};
  for (final _RepayLine line in lines) {
    grouped.putIfAbsent(line.date, () => <AppLedgerRowData>[]).add(line.data);
  }
  return <AppLedgerGroupData>[
    for (final MapEntry<String, List<AppLedgerRowData>> e in grouped.entries)
      AppLedgerGroupData(dateLabel: e.key, rows: e.value),
  ];
}

class _RepayLine {
  const _RepayLine({required this.date, required this.data, required this.at});
  final String date;
  final AppLedgerRowData data;
  final int at;
}

/// 贷款详情页「历史还款」区块：累计口径 + 逐笔已还记录。
/// 【所属模块】screens/ledger/liability_detail · 贷款
/// 【实现功能】把 azLoanRepayTotals 与 azLoanRepayGroups 的现算结果铺成一段；无记录时给空态文案。
/// 【使用限制】纯展示；不写库、不刷新快照；区块级留白由骨架统一插入。
/// 【入参与结果】构造收 AzLiabilityDetailContext；build 返回 AppFunctionSection。
/// 【异常与调用方处理】不抛异常。
class AzLoanRepayHistory extends StatelessWidget {
  const AzLoanRepayHistory({super.key, required this.ctx});

  final AzLiabilityDetailContext ctx;

  @override
  Widget build(BuildContext context) {
    final Map<String, double> totals = azLoanRepayTotals(ctx);
    final List<AppLedgerGroupData> groups = azLoanRepayGroups(ctx);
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
                  label: '累计实还', value: MoneyFormat.yuan(totals['repaidTotal'] ?? 0)),
              AppInfoItem(
                  label: '累计已还本金',
                  value: MoneyFormat.yuan(totals['repaidPrincipal'] ?? 0)),
              AppInfoItem(
                  label: '上线前已还期数',
                  value: '${(totals['openingTerms'] ?? 0).toInt()} 期'),
              AppInfoItem(
                  label: '总亏损', value: MoneyFormat.yuan(ctx.row.money('total_loss'))),
            ]),
            const SizedBox(height: AppSpacingSpec.gapMd),
            if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapLg),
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
