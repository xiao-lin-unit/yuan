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
import 'package:yuan/screens/entry/widgets/flow_account_picker.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/service/image/image_category.dart';
import 'package:yuan/service/image/image_validator.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/styles/theme_tokens.dart' hide AppIconSize;

/// 【所属模块】screens/entry · 支出录入页
/// 【实现功能】全屏记账页：关闭 + 居中标题的顶栏 → 类型网格独占上半区 →
///   备注与实时金额 → 快捷信息行 → 底部金额键盘；原型没有的字段收在「更多」展开块。
/// 【使用限制】复用的全是抽象公共组件（AppPageScaffold / AppAmountKeypad /
///   AppIconBadge / AppImageRef / SingleImagePickerWidget）；业务部件为本页私有，
///   不与收入页共享、不用形态标记字段切类型；页面不写库，只产出 FlowRecordDraft。
/// 【入参与结果】[showExpenseRecordPage] 收 context，返回 `Future<FlowRecordDraft?>`；取消返回 null。
/// 【异常与调用方处理】校验失败用 AppFeedback 提示并留在页面；写库异常由调用方 try/catch。
///
/// 【输入法口径】本页挂**根 Navigator** 的全屏 route（在 AppShell 之上），
/// 因此脱离了 AppShell 那层 Scaffold；最外层补一层 [Material] 只提供
/// TextField / InkWell 需要的 Material 祖先，**不建第二层 Scaffold、不读
/// viewInsets、不做 resize**，系统输入法直接盖住下半部分内容，不像挂在
/// ShellRoute body 里的页面那样被整体上顶。这是有意的例外，只影响两张
/// 录入页，账户编辑器等二级 Sheet 仍走原来的键盘避让。
Future<FlowRecordDraft?> showExpenseRecordPage(BuildContext context) async =>
    Navigator.of(context, rootNavigator: true).push<FlowRecordDraft>(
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
    // 按类别分组的图标网格，不是下拉选择；null = 弹层里的「不选择账户」。
    final int? picked = await showFlowAccountPicker(
      context,
      accounts: accounts,
      selected: _accountId,
    );
    setState(() => _accountId = picked);
  }

  /// 日期与时间都由用户改：先选日期、再选时间，一次动作产出一个完整
  /// [DateTime]；任一步取消则整次不落值，不出现「日期改了时间没改」的半成品。
  /// 与项目 AppDatePicker 一样用系统选择器，但这里是页面级 chip，不走
  /// FieldConfig 声明式装配。
  Future<void> _pickOccurredAt() async {
    final DateTime now = DateTime.now();
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(now.year - 20),
      lastDate: DateTime(now.year + 1),
    );
    if (date == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (time == null || !mounted) return;
    setState(() => _occurredAt = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ));
  }

  void _toggleMore() => setState(() => _more = !_more);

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

    return Material(
      color: cs.surface,
      child: AppPageScaffold(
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
            // 顶栏：X 关闭 + 居中标题，下面一条分隔线。
            SizedBox(
              height: AppSpacingSpec.gapControl,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(AppIcons.clear),
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Text('支出', style: theme.textTheme.titleLarge),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant),
            // 类型选择向上对齐：独占一块可伸缩区域，网格从顶部开始排；
            // 类型少时下方自然留白，类型多时只有这一块下滑，下面几行不动。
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
            // 以下为向下对齐组：非 flex、紧跟可伸缩的类型区之后，恒定贴在
            // 键盘上沿；「更多」展开时由上面的 Expanded 让位，不溢出。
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
                        hintText: '点此输入备注...',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapSm),
                  Text(
                    amount.toStringAsFixed(1),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: context.tokens.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacingSpec.gapXs),
                  Text('CNY', style: theme.textTheme.bodyMedium),
                  InkWell(
                    onTap: _toggleMore,
                    child: Icon(
                      _more ? AppIcons.expandMore : AppIcons.chevronRight,
                      size: AppIconSize.sm,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            // 快捷信息行：账户 / 日期时间 / 报销状态 / 更多。
            // 「更多」只展开本页确有的补充字段（付给谁、小票照片），
            // 不因为参考图里有就硬摆没有的功能；报销状态只有这一处入口。
            _ChipRow(
              chips: <_Chip>[
                _Chip(label: accountName, onTap: () => unawaited(_pickAccount())),
                _Chip(
                    label: _dateLabel(_occurredAt),
                    onTap: () => unawaited(_pickOccurredAt())),
                _Chip(
                  label: _reimbursable ? '报销' : '不报销',
                  active: _reimbursable,
                  onTap: () => setState(() => _reimbursable = !_reimbursable),
                ),
                _Chip(
                  label: _more ? '收起' : '更多',
                  onTap: _toggleMore,
                ),
              ],
            ),
            if (_more) _moreBlock(context),
          ],
        ),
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
        ],
      ),
    );
  }
}

/// 快捷信息行的一枚胶囊：只摆文字与点击，不持有业务状态。
class _Chip {
  const _Chip({
    required this.label,
    required this.onTap,
    this.active = false,
  });
  final String label;
  final VoidCallback onTap;

  /// 选中态：主题色底 + onPrimary 文字；未选白底 + 发丝线描边。
  /// 只影响外观，不参与业务口径。
  final bool active;
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.chips});
  final List<_Chip> chips;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = AppColorSpec.global(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingSpec.gapMd,
        vertical: AppSpacingSpec.gapXs,
      ),
      child: Row(
        children: <Widget>[
          for (final _Chip c in chips) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(right: AppSpacingSpec.gapXs),
              child: Material(
                color: c.active ? cs.primary : cs.surface,
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(AppRadiusSpec.surfaceCard),
                  side: c.active
                      ? BorderSide.none
                      : BorderSide(
                          color: cs.outlineVariant,
                          width: AppBorderSpec.hairline,
                        ),
                ),
                child: InkWell(
                  borderRadius:
                      BorderRadius.circular(AppRadiusSpec.surfaceCard),
                  onTap: c.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacingSpec.gapMd,
                      vertical: AppSpacingSpec.gapXs,
                    ),
                    child: Text(
                      c.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: c.active ? cs.onPrimary : cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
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
