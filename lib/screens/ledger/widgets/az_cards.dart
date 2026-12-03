import 'package:material_ui/material_ui.dart';

import '../../../database/ledger/az_math.dart';
import '../../../database/ledger/az_record.dart';
import '../../../database/ledger/az_schema.dart';
import '../../../service/core/az_type_policy.dart';
import 'package:yuan/components/components.dart' as kit;
import 'package:yuan/components/function/app_function_layout.dart';
import 'package:yuan/components/icon/app_icon_badge.dart';
import '../../../styles/app_fixed_colors.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/icons/app_icons.dart';
import '../../../styles/app_decorations.dart';
import '../../../styles/theme_tokens.dart';
import '../../../utils/money_format.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import '../../../styles/app_typography.dart';

// ── 组件私有尺寸（只服务本文件，全部引用全局令牌）───────────────
const double _kIconSize = 36;
const double _kIconGlyphSize = AppIconSize.medium;
const double _kCardMinHeight = 76;
const double _kBadgeRadius = AppRadiusSpec.small;
const double _kGroupHeaderHeight = kMinTapTarget;

/// 资产 / 负债类型 → 语义图标。与账户页 `accountTypeIcon` 同一写法：
/// 映射放在业务模块内（不进全局图标表），因为只有资债列表 / 详情用得到。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】按 AzTypeSpec.code 返回已有矢量图标，不新增图标资产。
/// 【使用限制】只读函数；未知编码回退 AppIcons.other，调用方不得据此判断类型合法性。
/// 【入参与结果】收 AzTypeSpec；返回 IconData。
/// 【异常与调用方处理】不抛异常；调用方需先用 AzSchema.byCode 判空再取图标。
IconData azTypeIcon(AzTypeSpec spec) => switch (spec.code) {
      'A3' => AppIcons.salary,
      'A4' => AppIcons.investment,
      'A5' => AppIcons.investment,
      'A6' => AppIcons.category,
      'A7' => AppIcons.property,
      'A8' => AppIcons.car,
      'A9' => AppIcons.giftMoney,
      'A10' => AppIcons.category,
      'A11' => AppIcons.other,
      '贷款' => AppIcons.accountBank,
      '分期' => AppIcons.accountCreditCard,
      _ => AppIcons.other,
    };

/// A1 / A2 只读镜像卡：两块数字由账户侧现场聚合，不允许在资产页新建或改金额。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】展示「卡里和手上的钱」与「暂时动不了的钱」，点击切到账户页。
/// 【使用限制】只读；数值由调用方从 AccountController.stats 传入；本组件不读库、不写库。
/// 【入参与结果】构造收 spendable / restricted / onTap；build 返回 Widget。
/// 【异常与调用方处理】不抛异常；onTap 的异常由调用方处理。
class AzMirrorCards extends StatelessWidget {
  const AzMirrorCards({
    super.key,
    required this.spendable,
    required this.restricted,
    required this.onTap,
  });

  final double spendable;
  final double restricted;
  final VoidCallback onTap;

  Widget _card(BuildContext context, String label, double value) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceTile),
          child: kit.AppMetricCard(
            label: label,
            value: MoneyFormat.yuan0(value),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _card(context, '卡里和手上的钱', spendable),
            const SizedBox(width: AppSpacingSpec.gapXs),
            _card(context, '暂时动不了的钱', restricted),
          ],
        ),
      );
}

/// 一个「类型组」分区：组标题可折叠，组内按具体类型分块。
/// 分组头与账户页 `_AccountGroupHeader` 逐行同构（箭头 / 段名 / 数量徽章 / 合计）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】渲染一个 AzGroupStat 的折叠分区：标题行 + 展开后的具体类型块。
/// 【使用限制】纯展示，不读库不写库；折叠状态由 home 页持有；空组渲染「暂无记录」。
/// 【入参与结果】构造收 group / data / collapsed / onToggle / onTap；build 返回 Widget。
/// 【异常与调用方处理】不抛异常；onTap 的异常由调用方（页面）自行 try/catch。
class AzGroupSection extends StatelessWidget {
  const AzGroupSection({
    super.key,
    required this.group,
    required this.data,
    required this.collapsed,
    required this.onToggle,
    required this.onTap,
  });

  final AzGroupStat group;
  final AzData data;
  final bool collapsed;
  final VoidCallback onToggle;
  final void Function(AzRecord row) onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = AppColorSpec.global(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacingSpec.gapMd,
              AppSpacingSpec.gapXs,
              AppSpacingSpec.gapMd,
              AppSpacingSpec.gapXxs,
            ),
            child: SizedBox(
              height: _kGroupHeaderHeight,
              child: Row(
                children: <Widget>[
                  AnimatedRotation(
                    turns: collapsed ? 0 : 0.5,
                    duration: AppMotion.short,
                    child: Icon(
                      AppIcons.expandMore,
                      size: AppIconSize.medium,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapXs),
                  Expanded(
                    child: Text(group.label, style: context.appText.sectionHeader),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapXs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacingSpec.gapXs,
                      vertical: AppSpacingSpec.gapXxs,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(_kBadgeRadius),
                    ),
                    child: Text('${group.entryCount}',
                        style: context.appText.caption),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapSm),
                  Text(
                    MoneyFormat.yuan0(group.total),
                    style: context.appText.menuTitle
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!collapsed) ...<Widget>[
          for (final AzTypeBlock block in group.typeBlocks)
            AzTypeBlockView(block: block, data: data, onTap: onTap),
          if (group.entryCount == 0)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingSpec.gapMd,
                vertical: AppSpacingSpec.gapXs,
              ),
              child: Text('暂无记录', style: context.appText.caption),
            ),
        ],
      ],
    );
  }
}

/// 组内一个具体类型（如「A4（股票）」）的条目块。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】渲染类型小标题、条目数与小计，并逐条列出该类型的记录卡片。
/// 【使用限制】纯展示；金额经 AzMath.valueOf 读次表，不写库。
/// 【入参与结果】构造收 block / data / onTap；build 返回 Widget。
/// 【异常与调用方处理】不抛异常；未登记类型按 0 金额展示。
class AzTypeBlockView extends StatelessWidget {
  const AzTypeBlockView({
    super.key,
    required this.block,
    required this.data,
    required this.onTap,
  });

  final AzTypeBlock block;
  final AzData data;
  final void Function(AzRecord row) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacingSpec.gapXxs,
              bottom: AppSpacingSpec.gapXxs,
            ),
            // 两个裸 Text 在 Row 里都拿 **unbounded** 横向约束：金额一长
            // （如 ¥1,234,567）+ 分组名一长，两者自然宽相加就超父宽，
            // 右侧 RenderFlex 溢出。改各占一半的 Expanded，把有界宽度
            // 交给 Text，ellipsis 才生效；右格 textAlign.end 保持「分组名
            // 靠左 / N 条 · 金额靠右」的原观感，spaceBetween 随之退场。
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    block.spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.appText.caption,
                  ),
                ),
                Expanded(
                  child: Text(
                    '${block.rows.length} 条 · ${MoneyFormat.yuan0(block.total)}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.appText.caption,
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < block.rows.length; i++)
            AzEntryCard(
              row: block.rows[i],
              spec: block.spec,
              amount: AzMath.valueOf(data, block.rows[i], block.spec),
              index: i,
              onTap: () => onTap(block.rows[i]),
            ),
        ],
      ),
    );
  }
}

/// 一条资产 / 负债的列表卡片：与账户页 [AccountCard] 同一外壳，
/// 统一走组件库 AppRowTile（中性图标底 + 固定彩色 + 发丝线卡面）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】显示类型固定彩色图标、名称、类型/备注、右侧金额与状态徽章，点击跳详情。
/// 【使用限制】纯展示，不写库；金额只用于展示；图标颜色不跟随主题。
/// 【入参与结果】构造收 row / spec / amount / index / onTap；build 返回 Widget。
/// 【异常与调用方处理】不抛异常；名称缺失显示「未命名」。
class AzEntryCard extends StatelessWidget {
  const AzEntryCard({
    super.key,
    required this.row,
    required this.spec,
    required this.amount,
    required this.index,
    required this.onTap,
  });

  final AzRecord row;
  final AzTypeSpec spec;
  final double amount;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppThemeTokens tokens = context.tokens;
    final ColorScheme cs = AppColorSpec.global(context);
    final String name = row.text('name').isEmpty ? '未命名' : row.text('name');
    final String note = row.text('note');
    final String status = row.text('status');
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
          MoneyFormat.yuan0(amount),
          style: context.appText.amount.copyWith(
            color: liability ? tokens.expense : null,
          ),
        ),
        badge: status.isNotEmpty
            ? kit.AppValueBadge(
                status,
                color: overdue ? tokens.warning : cs.primary,
              )
            : null,
        tone: overdue ? tokens.warning : null,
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
const Set<String> _kDateDetailCols = <String>{
  'start_date', 'end_date', 'due_at', 'repaid_at', 'drawn_at',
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
  'auto': '软件生成',
  'user': '用户主动还款',
  'waive_unbilled': '免收未出账手续费',
  'charge_all_remaining': '收齐剩余各期手续费',
  'charge_one_more': '只加收一期手续费',
  'ratio_of_remaining': '按剩余本金比例收',
  'extra_service_fee': '另收一笔服务费',
  'mortgaged': '已抵押',
  'unmortgaged': '未抵押',
};

/// 一行记录 → AppInfoGrid 的条目列表（剔除纯技术列，金额按元格式化）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】把一条主表 / 次表 / 附表记录按 AzSchema 列清单转成详情信息格，金额列走 MoneyFormat。
/// 【使用限制】只读派生；不含 BuildContext；未登记列返回空列表。
/// 【入参与结果】收 AzRecord；返回 List<AppInfoItem>。
/// 【异常与调用方处理】不抛异常；空值显示「—」。
List<AppInfoItem> azInfoItems(AzRecord record) {
  final List<AppInfoItem> out = <AppInfoItem>[];
  for (final AzColumn c in AzSchema.columnsFor(record.table)) {
    if (_kHiddenDetailCols.contains(c.name)) continue;
    final Object? raw = record.fields[c.name];
    final String value;
    if (raw == null || raw.toString().isEmpty) {
      value = '—';
    } else if (c.kind == AzInputKind.money) {
      value = MoneyFormat.yuan(record.money(c.name));
    } else if (_kDateDetailCols.contains(c.name)) {
      value = _detailDate(raw);
    } else if (c.kind == AzInputKind.choice ||
        (c.name == 'state' || c.name == 'status' ||
            c.name == 'record_source' || c.name == 'mortgage_state' ||
            c.name == 'settle_rule')) {
      value = _kDetailLabels[raw.toString()] ?? raw.toString();
    } else if (c.name.startsWith('has_') || c.name == 'archived') {
      // 0/1 布尔列直接摆 0/1 看不懂，统一成「是 / 否」。
      value = (raw.toString() == '1' || raw.toString() == 'true')
          ? '是'
          : '否';
    } else {
      value = raw.toString();
    }
    out.add(AppInfoItem(label: c.label, value: value));
  }
  return out;
}

/// 按类型策略展示次表信息：只列该类真正有意义的字段，中文标签、金额/日期/枚举/百分数各按现实格式。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】把 AzTypePolicy.infoColumns 转成详情信息格，不再把整张次表 DDL 平铺给用户。
/// 【使用限制】只读派生；字段名必须在该类型策略或 AzSchema 列清单中登记。
/// 【入参与结果】收一条次表记录与类型策略；返回 List<AppInfoItem>。
/// 【异常与调用方处理】不抛异常；缺值显示「—」；未登记字段用列名兜底。
List<AppInfoItem> azPolicyInfoItems(AzRecord record, AzTypePolicy policy) {
  final List<AppInfoItem> out = <AppInfoItem>[];
  final List<AzColumn> columns = AzSchema.columnsFor(record.table);
  for (final String col in policy.infoColumns) {
    AzFieldSpec? field;
    for (final AzFieldSpec f in policy.fields) {
      if (f.column == col) {
        field = f;
        break;
      }
    }
    AzColumn? column;
    for (final AzColumn c in columns) {
      if (c.name == col) {
        column = c;
        break;
      }
    }
    final String label = field?.label ?? column?.label ?? col;
    final Object? raw = record.fields[col];
    final String value;
    if (raw == null || raw.toString().isEmpty) {
      value = '—';
    } else if (field?.kind == AzFieldKind.percent) {
      value = '${_percentLabel(record.money(col))}%';
    } else if (field?.kind == AzFieldKind.money ||
        column?.kind == AzInputKind.money) {
      value = MoneyFormat.yuan(record.money(col));
    } else if (field?.kind == AzFieldKind.date ||
        _kDateDetailCols.contains(col)) {
      value = _detailDate(raw);
    } else if (field?.kind == AzFieldKind.choice) {
      String shown = _kDetailLabels[raw.toString()] ?? raw.toString();
      for (final AzChoiceOption o in field?.options ?? <AzChoiceOption>[]) {
        if (o.value == raw.toString()) shown = o.label;
      }
      value = shown;
    } else if (field?.kind == AzFieldKind.toggle ||
        col.startsWith('has_')) {
      value = (raw.toString() == '1' || raw.toString() == 'true') ? '是' : '否';
    } else if (field?.kind == AzFieldKind.integer) {
      value = raw.toString();
    } else {
      value = _kDetailLabels[raw.toString()] ?? raw.toString();
    }
    out.add(AppInfoItem(label: label, value: value));
  }
  return out;
}

String _percentLabel(double v) {
  final String s = (v * 100).toStringAsFixed(4);
  return s.contains('.')
      ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : s;
}

/// 毫秒时间戳 → YYYY-MM-DD；已是文本则原样显示。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】把详情里的 INTEGER 日期列格式化，避免直接展示时间戳。
/// 【使用限制】只读；非法值原样返回。
/// 【入参与结果】收原始值；返回 String。
/// 【异常与调用方处理】不抛异常。
String _detailDate(Object? raw) {
  final int? ms = raw is num
      ? raw.toInt()
      : int.tryParse(raw.toString().trim());
  if (ms == null || ms <= 0) return raw.toString();
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  final String m = d.month.toString().padLeft(2, '0');
  final String day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

/// 与主表行关联的附属表记录，按表分块渲染（SheetSectionLabel + AppInfoGrid）。
/// 【所属模块】screens/ledger/widgets · 资债卡片
/// 【实现功能】遍历该侧所有附属表，按外键筛出属于本条主表记录的行，按表分块展示。
/// 【使用限制】纯展示；不做金额计算；次表由调用方单独展示，本函数跳过它。
/// 【入参与结果】收 data / mainId / side / subTable；返回 List<Widget>（可直接塞进 Column）。
/// 【异常与调用方处理】不抛异常；无附属记录时返回一段「暂无附属记录」文案。
List<Widget> azAttachedSections(
  AzData data,
  int mainId,
  String side,
  String subTable,
) {
  final String fk = side == 'asset' ? 'asset_id' : 'liability_id';
  final String prefix = side == 'asset' ? 'az_asset_' : 'az_liability_';
  final List<Widget> out = <Widget>[];
  for (final String table in AzSchema.allTables) {
    if (!table.startsWith(prefix) || table == subTable) continue;
    if (AzSchema.bySubTable(table) != null) continue;
    final List<AzRecord> rows = data.rowsOf(table)
        .where((AzRecord r) => r.intOf(fk) == mainId)
        .toList(growable: false);
    if (rows.isEmpty) continue;
    out.add(SheetSectionLabel(
        label: AzSchema.tableLabel(table), count: '${rows.length} 条'));
    // 这里是函数体里的语句级 for（out 已建好），不是列表字面量内的
    // collection-for，不能写 `for (...) ...<Widget>[...]`：那种语法只出现在
    // `[ ... ]` 里，放语句位置会报 Expected an identifier。直接 out.add 两次。
    for (final AzRecord r in rows) {
      out.add(AppInfoGrid(items: azInfoItems(r)));
      out.add(const SizedBox(height: AppSpacingSpec.gapXs));
    }
  }
  if (out.isEmpty) {
    out.add(const SheetCaption(text: '暂无附属记录'));
  }
  return out;
}
