part of '../az_cards.dart';
class AzEntryCard extends StatelessWidget {
  const AzEntryCard({
    super.key,
    required this.row,
    required this.spec,
    required this.amount,
    required this.index,
    required this.onTap,
    this.dragIndex,
  });

  final AzRecord row;
  final AzTypeSpec spec;

  /// 当前值；null 表示尚未录入实时价 / 净值，显示「—」不拿成本冒充市值。
  final double? amount;
  final int index;
  final VoidCallback onTap;
  final int? dragIndex;

  @override
  Widget build(BuildContext context) {
    final AppThemeTokens tokens = context.tokens;
    final ColorScheme cs = AppColorSpec.global(context);
    final String name = row.text('name').isEmpty ? '未命名' : row.text('name');
    final String note = row.text('note');
    final String status = row.text('status');
    // 主表 status 是英文 code（normal / overdue / settled），徽章不能直接摆给
    // 用户；与详情页共用 _kDetailLabels 一套中文，避免两处不一致。
    final String statusLabel = _kDetailLabels[status] ?? status;
    final bool overdue = status == '逾期' || status == 'overdue';
    final bool liability = spec.side == 'liability';
    final IconData typeIcon = azTypeIcon(spec);
    final FixedIconPalette fixed = AppFixedColors.forIcon(typeIcon);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
      child: kit.AppRowTile(
        title: name,
        subtitle: <String>[
          spec.label,
          if (note.isNotEmpty) note,
        ].join(' · '),
        leading: Container(
          width: AppSpacingSpec.gapPageBottom,
          height: AppSpacingSpec.gapPageBottom,
          decoration: BoxDecoration(
            color: fixed.background,
            borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
          ),
          child: kit.AppIcon(
            typeIcon,
            size: kit.AppIconSize.md,
            color: fixed.foreground,
          ),
        ),
        trailing: Text(
          amount == null ? '—' : MoneyFormat.yuan0(amount!),
          style: context.appText.amount.copyWith(
            color: liability ? tokens.expense : null,
          ),
        ),
        badge: statusLabel.isNotEmpty
            ? kit.AppValueBadge(
                statusLabel,
                color: overdue ? tokens.warning : cs.primary,
              )
            : null,
        tone: overdue ? tokens.warning : null,
        dragIndex: dragIndex,
        onTap: onTap,
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// 详情页字段展示（资产 / 负债两页共用，样式走账户页同一套组件）
// ══════════════════════════════════════════════════════════════════

const Set<String> _kHiddenDetailCols = <String>{
  'id', 'book_id', 'created_at', 'updated_at', 'revision', 'sort_order',
  'archived', 'deleted_at', 'delete_reason',
  'asset_id', 'liability_id', 'sub_asset_id', 'sub_liability_id',
  // 判别列已在详情页标题里显示；图标 key / 各种外键 id / 留痕标记属于技术字段，
  // 详情只读区不必把 DDL 全列平铺给用户（要-13 只展示业务字段）。
  'asset_class', 'liability_type', 'icon_key', 'manual_adjusted',
  'link_account_id', 'link_asset_id', 'mount_creditcard_id',
  'repay_account_id', 'default_account_id', 'debit_account_id',
  'credit_account_id', 'buy_id', 'sell_id',
};

/// 详情里按「日期」显示的毫秒列，不再把一串时间戳直接摆给用户。
/// 覆盖 AzSchema 中全部业务日期列：购入日期（bought_at）、借出日期（lent_at）、
/// 到账时间（received_at）、发生日 / 时间（occurred_at）等由镜像或动作写入，
/// 未登记进本集合的 INTEGER 列会落成原始毫秒串。
const Set<String> _kDateDetailCols = <String>{
  'start_date', 'end_date', 'due_at', 'repaid_at', 'drawn_at',
  'bought_at', 'lent_at', 'received_at', 'occurred_at', 'sold_at',
  'settled_at', 'start_at', 'end_at',
};

/// 详情里枚举 code → 中文（与新增表单同一套显示文案）。
const Map<String, String> _kDetailLabels = <String, String>{
  'equal_principal': '等额本金',
  'equal_installment': '等额本息',
  'interest_first': '先息后本',
  'lump_sum': '到期一次性还本付息',
  'revolving': '随借随还',
  'month': '按月',
  'quarter': '按季',
  'year': '按年',
  'day': '按天',
  'week': '按周（每周六）',
  'normal': '正常',
  'overdue': '逾期',
  'settled': '已结清',
  'pending': '待还',
  'paid': '已还',
  'cancelled': '已取消',
  'withdrawn': '已撤回',
  'auto': '软件生成',
  'user': '用户主动还款',
  'waive_unbilled': '免收未出账手续费',
  'charge_all_remaining': '收齐剩余各期手续费',
  'charge_one_more': '只加收一期手续费',
  'ratio_of_remaining': '按剩余本金比例收',
  'extra_service_fee': '另收一笔服务费',
  'mortgaged': '已抵押',
  'unmortgaged': '未抵押',
  'partial': '部分收回',
  'collected': '已收回',
  'bad': '可能收不回',
  'inactive': '未生效',
};

/// 一行记录 → AppInfoGrid 的条目列表（剔除纯技术列，金额按元格式化）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】把一条主表 / 次表 / 附表记录按 AzSchema 列清单转成详情信息格，金额列走 MoneyFormat。
/// 【使用限制】只读派生；不含 BuildContext；未登记列返回空列表。
/// 【入参与结果】收 AzRecord；返回 `List<AppInfoItem>`。
/// 【异常与调用方处理】不抛异常；空值显示「—」。