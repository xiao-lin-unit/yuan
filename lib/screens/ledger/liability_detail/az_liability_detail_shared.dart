import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/database/ledger/az_record.dart';
import 'package:yuan/styles/app_typography.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/utils/money_format.dart';
import 'package:yuan/screens/ledger/widgets/az_cards.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_context.dart';
import 'package:yuan/screens/ledger/liability_detail/az_liability_detail_sections.dart';

const String _kNoSub = '尚未录入次表。';
const String _kSubSection = '专属信息';

/// 从负债侧取唯一一条待还记录（未来永远只有一条 pending / overdue）。
/// 【所属模块】screens/ledger/liability_detail · 共享
/// 【实现功能】按类型声明的还款附表名筛未还记录，按期号取最早一条。
/// 【使用限制】纯内存只读派生；不读账户表、不预测未来期数。
/// 【入参与结果】收 data / liabilityId / 还款附表名；返回 AzRecord?。
/// 【异常与调用方处理】不抛异常；无记录返回 null。
AzRecord? azCurrentPlan(AzData data, int liabilityId, String planTable) {
  final List<AzRecord> rows = data
      .rowsOf(planTable)
      .where((AzRecord r) =>
          r.intOf('liability_id') == liabilityId &&
          (r.text('state') == 'pending' || r.text('state') == 'overdue'))
      .toList();
  if (rows.isEmpty) return null;
  rows.sort((AzRecord a, AzRecord b) =>
      a.intOf('term_no').compareTo(b.intOf('term_no')));
  return rows.first;
}

String azLiabilityDateLabel(int ms) {
  if (ms <= 0) return '—';
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  final String m = d.month.toString().padLeft(2, '0');
  final String day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

/// 还款附表 state 与主表 status 共用一套中文标签，界面不摆英文 code。
/// 【所属模块】screens/ledger/liability_detail · 共享
/// 【实现功能】把 pending / overdue / paid / cancelled / withdrawn / normal / settled 映射成中文，未登记值原样兜底。
/// 【使用限制】纯字符串映射；不读库、不写库。
/// 【入参与结果】收状态 code；返回中文标签。
/// 【异常与调用方处理】不抛异常。
String azLiabilityStateLabel(String state) => switch (state) {
      'pending' => '待还',
      'overdue' => '逾期',
      'paid' => '已还',
      'cancelled' => '已取消',
      'withdrawn' => '已撤回',
      'normal' => '正常',
      'settled' => '已结清',
      _ => state.isEmpty ? '—' : state,
    };

/// 贷款 / 分期共用的两段区块实现：差异只在 planTable，由具体类型文件声明。
/// 【所属模块】screens/ledger/liability_detail · 共享
/// 【实现功能】渲染「当期应还」与「类型 · 专属信息」两段，供两个类型 section 继承。
/// 【使用限制】纯展示；不读库；plan 与 dueTotal 由骨架现算后经 context 传入。
/// 【入参与结果】收 context / AzLiabilityDetailContext；返回 Widget。
/// 【异常与调用方处理】不抛异常。
abstract class AzLiabilitySectionsBase extends AzLiabilityDetailSections {
  const AzLiabilitySectionsBase();

  @override
  bool get isInstallment => false;

  @override
  Widget buildDueBlock(BuildContext context, AzLiabilityDetailContext ctx) {
    final AzRecord? plan = ctx.plan;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: AppInfoGrid(
        groupLabel: '当期应还',
        items: <AppInfoItem>[
          AppInfoItem(label: '合计应还', value: MoneyFormat.yuan(ctx.dueTotal)),
          AppInfoItem(
            label: '期号',
            value: plan == null || plan.text('term_no').isEmpty
                ? '—'
                : '第 ${plan.text('term_no')} 期',
          ),
          AppInfoItem(
            label: '应还日',
            value: plan == null
                ? '—'
                : azLiabilityDateLabel(plan.intOf('due_at')),
          ),
          AppInfoItem(
            label: '状态',
            value: plan == null
                ? '无待还记录'
                : azLiabilityStateLabel(plan.text('state')),
          ),
        ],
      ),
    );
  }

  @override
  Widget buildSubInfoBlock(BuildContext context, AzLiabilityDetailContext ctx) {
    final AzRecord? sub = ctx.sub;
    final String label = ctx.spec?.label ?? '';
    return AppFunctionSection(
      title: '$label · $_kSubSection',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: sub == null
            ? Text(_kNoSub, style: context.appText.caption)
            : AppInfoGrid(
                items: ctx.policy == null
                    ? azInfoItems(sub)
                    : azPolicyInfoItems(sub, ctx.policy!),
              ),
      ),
    );
  }
}
