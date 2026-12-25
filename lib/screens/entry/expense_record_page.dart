import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/components.dart'
    show
        AppAmountKeypad,
        AppFeedback,
        AppIconBadge,
        AppIcons,
        AppImageRef,
        ImageShape,
        SingleImagePickerWidget;
import 'package:yuan/components/scaffold/app_page_scaffold.dart';
import 'package:yuan/components/tokens/app_metrics.dart';
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/database/flow/flow_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart' hide AppIconSize;

/// 【所属模块】screens/entry · 支出录入页
/// 【实现功能】按原型的全屏记账页收集一笔支出：顶栏 → 5 列分类图标网格 →
///   账户 / 时间行 → 备注与实时金额 → 底部数字键盘；原型没有的字段收在「更多信息」里。
/// 【使用限制】复用的全是抽象公共组件（AppPageScaffold / AppAmountKeypad /
///   AppIconBadge / AppImageRef / SingleImagePickerWidget）；业务部件为本页私有，
///   不与收入页共享、不用形态标记字段切类型；页面不写库，只产出 FlowRecordDraft。
/// 【入参与结果】[showExpenseRecordPage] 收 context，返回 `Future<FlowRecordDraft?>`；取消返回 null。
/// 【异常与调用方处理】校验失败用 AppFeedback 提示并留在页面；写库异常由调用方 try/catch。
Future<FlowRecordDraft?> showExpenseRecordPage(BuildContext context) async =>
    Navigator.of(context).push<FlowRecordDraft>(
      MaterialPageRoute<FlowRecordDraft>(
        builder: (BuildContext _) => const ExpenseRecordPage(),
      ),
    );

class ExpenseRecordPage extends StatefulWidget {
  const ExpenseRecordPage({super.key});

  @override
  State<ExpenseRecordPage> createState() => _ExpenseRecordPageState();
}

class _ExpenseRecordPageState extends State<ExpenseRecordPage> {
  // 表达式由页面持有，键盘纯受控；金额只在保存时定案。
  String _expression = '';
  int? _categoryId;
  int? _accountId;
  late DateTime _occurredAt;
  final TextEditingController _note = TextEditingController();
  final TextEditingController _counterparty = TextEditingController();
  bool _more = false;
  bool _reimbursable = false;
  ImageCandidate? _image;

  @override
  void initState() {
    super.initState();
    _occurredAt = DateTime.now();
    final List<AccountRecord> accounts = _accountsOf(context);
    if (accounts.isNotEmpty) _accountId = accounts.first.id;
  }

  @override
  void dispose() {
    _note.dispose();
    _counterparty.dispose();
    super.dispose();
  }

  List<AccountRecord> _accountsOf(BuildContext context) =>
      context
          .read<AccountController>()
          .payableAccountsFor(null)
          .toList(growable: false);

  List<CategoryRecord> _categoriesOf(BuildContext context) => context
      .read<CategoryController>()
      .visible(CategoryKind.expense)
      .toList(growable: false);

  void _onExpression(String value) => setState(() => _expression = value);

  Future<void> _pickAccount() async {
    final List<AccountRecord> accounts = _accountsOf(context);
    if (accounts.isEmpty) {
      AppFeedback.of(context).error('暂无可选账户，请先到「账户」页新建。');
      return;
    }
    final int? picked = await showDialog<int>(
      context: context,
      builder: (BuildContext ctx) => SimpleDialog(
        title: const Text('选择付款账户'),
        children: <Widget>[
          for (final AccountRecord a in accounts)
            if (a.id != null)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(a.id),
                child: Text(a.name),
              ),
        ],
      ),
    );
    if (picked != null) setState(() => _accountId = picked);
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(now.year - 20),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() => _occurredAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _occurredAt.hour,
          _occurredAt.minute,
        ));
  }

  void _save(double amount) {
    if (amount <= 0) {
      AppFeedback.of(context).error('请填写大于 0 的金额');
      return;
    }
    if (_categoryId == null) {
      AppFeedback.of(context).error('请选择分类');
      return;
    }
    if (_accountId == null) {
      AppFeedback.of(context).error('请选择付款账户');
      return;
    }
    Navigator.of(context).pop(FlowRecordDraft(
      kind: FlowKind.expense,
      amount: amount,
      categoryId: _categoryId!,
      accountId: _accountId!,
      occurredAt: _occurredAt,
      counterparty: _counterparty.text.trim(),
      note: _note.text.trim(),
      reimburseState: _reimbursable
          ? FlowReimburseState.pending
          : FlowReimburseState.none,
      imageCandidate: _image,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    final List<CategoryRecord> categories = _categoriesOf(context);
    final List<AccountRecord> accounts = _accountsOf(context);
    final double amount = AppAmountKeypad.evaluate(_expression);
    final List<AccountRecord> matched = accounts
        .where((AccountRecord a) => a.id == _accountId)
        .toList(growable: false);
    final String accountName =
        matched.isEmpty ? '选择付款账户' : matched.first.name;

    return AppPageScaffold(
      showAppBar: false,
      scrollable: false,
      padding: const EdgeInsets.fromLTRB(0, 0, 0, AppSpacingSpec.gapSm),
      bottom: AppAmountKeypad(
        expression: _expression,
        onChanged: _onExpression,
        onSubmit: _save,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 顶栏：返回 + 居中标题，下面一条分隔线（原型同构）。
          SizedBox(
            height: AppSpacingSpec.gapControl,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    icon: const Icon(AppIcons.chevronLeft),
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Text('支出', style: theme.textTheme.titleLarge),
              ],
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant),
          const SizedBox(height: AppSpacingSpec.gapMd),
          // 类型选择向上对齐：这一块吃掉所有剩余高度，网格从顶部开始排，
          // 分类少时下方自然就是留白；分类多（31 个预设）时只有这一块可滚，
          // 账户 / 备注 / 键盘始终贴在底部，互不挤压。
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacingSpec.gapMd,
                  vertical: AppSpacingSpec.gapSm,
                ),
                child: _CategoryGrid(
                  categories: categories,
                  selected: _categoryId,
                  onPick: (int id) => setState(() => _categoryId = id),
                ),
              ),
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant),
          // 以下为向下对齐组：非 flex、紧跟在可伸缩的类型区之后，
          // 于是恒定贴在键盘上沿；更多信息展开时由上面的 Expanded 让位。
          // 账户 / 时间行：与原型「账户 … 今天 17:57」同一行两块。
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingSpec.gapMd,
              vertical: AppSpacingSpec.gapXs,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: InkWell(
                    onTap: () => unawaited(_pickAccount()),
                    child: Text(accountName, style: theme.textTheme.bodyLarge),
                  ),
                ),
                InkWell(
                  onTap: () => unawaited(_pickDate()),
                  child: Text(
                    _dateLabel(_occurredAt),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: cs.outlineVariant),
          // 备注 + 实时金额：键盘求值只作展示，保存时才定案。
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingSpec.gapMd,
              vertical: AppSpacingSpec.gapXs,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _note,
                    decoration: const InputDecoration(
                      hintText: '请输入备注',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(width: AppSpacingSpec.gapSm),
                Text(
                  amount.toStringAsFixed(2),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: context.tokens.expense,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          // 原型里没有的字段收进「更多信息」，默认收起不挡主界面。
          InkWell(
            onTap: () => setState(() => _more = !_more),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacingSpec.gapMd,
                vertical: AppSpacingSpec.gapXs,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '更多信息',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  Icon(
                    _more ? AppIcons.clear : AppIcons.expandMore,
                    size: AppIconSize.sm,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_more) _moreBlock(context),
        ],
      ),
    );
  }

  Widget _moreBlock(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapMd,
        vertical: AppSpacingSpec.gapXs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _counterparty,
            decoration: const InputDecoration(
              labelText: '付给谁',
              isDense: true,
            ),
          ),
          const SizedBox(height: AppSpacingSpec.gapSm),
          Row(
            children: <Widget>[
              Expanded(child: Text('小票照片', style: theme.textTheme.bodyMedium)),
              SingleImagePickerWidget(
                category: ImageCategory.receipt,
                size: AppSpacingSpec.gapLg,
                onImageChanged: (Object? v) => setState(
                  () => _image = v is ImageCandidate ? v : null,
                ),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text('这条能报销吗', style: theme.textTheme.bodyMedium),
              ),
              Switch(
                value: _reimbursable,
                onChanged: (bool v) => setState(() => _reimbursable = v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 日期文案：今天 / 昨天 / 前天 + HH:mm，其余 MM.DD HH:mm。
String _dateLabel(DateTime at) {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int diff = today.difference(DateTime(at.year, at.month, at.day)).inDays;
  final String hm =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final String md =
      '${at.month.toString().padLeft(2, '0')}.${at.day.toString().padLeft(2, '0')}';
  return switch (diff) {
    0 => '今天 $hm',
    1 => '昨天 $hm',
    2 => '前天 $hm',
    _ => '$md $hm',
  };
}

/// 本页私有的 5 列分类网格（业务部件不跨页复用）。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.selected,
    required this.onPick,
  });

  final List<CategoryRecord> categories;
  final int? selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    const int columns = 5;
    const double gap = AppSpacingSpec.gapSm;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double tile = constraints.hasBoundedWidth
            ? (constraints.maxWidth - (columns - 1) * gap) / columns
            : AppSpacingSpec.gapSectionLoose;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final CategoryRecord c in categories)
              if (c.id != null)
                SizedBox(
                  width: tile,
                  child: _CategoryTile(
                    category: c,
                    selected: c.id == selected,
                    onTap: () => onPick(c.id!),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final CategoryRecord category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadiusSpec.surfaceCard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: AppSpacingSpec.gapPageBottom,
            height: AppSpacingSpec.gapPageBottom,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
              border: selected
                  ? Border.all(color: cs.primary, width: AppBorderSpec.hairline)
                  : null,
            ),
            alignment: Alignment.center,
            child: _iconOf(context),
          ),
          const SizedBox(height: AppSpacingSpec.gapXxs),
          Text(
            category.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconOf(BuildContext context) {
    final CategoryIcon icon = category.icon;
    const double size = AppSpacingSpec.gapXl;
    return switch (icon.kind) {
      CategoryIconKind.image => AppImageRef(
          ref: icon.imageRef,
          size: size,
          shape: ImageShape.circle,
        ),
      CategoryIconKind.text => Text(icon.value),
      CategoryIconKind.icon => AppIconBadge(
          icon: AppIcons.categoryIcon(icon.value),
          toneKey: category.name,
          size: size,
          iconSize: AppIconSize.sm,
        ),
    };
  }
}
