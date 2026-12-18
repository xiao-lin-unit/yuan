part of '../account_sheets.dart';
class _BindingPickerField extends StatefulWidget {
  const _BindingPickerField({
    required this.picks,
    required this.initial,
    required this.onChanged,
  });

  final List<CategoryPick<Object>> picks;
  final Set<Object> initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_BindingPickerField> createState() => _BindingPickerFieldState();
}

class _BindingPickerFieldState extends State<_BindingPickerField> {
  late Set<Object> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<Object>.of(widget.initial);
  }

  Future<void> _open() async {
    final Set<Object>? result = await CategoryPickerSheetContent.show<Object>(
      context,
      items: widget.picks,
      initialSelected: _selected,
      mode: CategoryPickMode.multiple,
      title: '选择支出分类',
    );
    if (result == null || !mounted) return;
    setState(() => _selected = Set<Object>.of(result));
    widget.onChanged(Set<Object>.of(result));
  }

  @override
  Widget build(BuildContext context) {
    final AppComponentColors component = AppColorSpec.component(context);
    final List<String> names = widget.picks
        .where((CategoryPick<Object> p) => _selected.contains(p.value))
        .map((CategoryPick<Object> p) => p.label)
        .toList(growable: false);
    final String summary = names.isEmpty
        ? '未选择表示不限制用途'
        : '${names.join('、')}（共 ${names.length} 个）';
    return GestureDetector(
      onTap: _open,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapSm,
          vertical: AppSpacingSpec.gapXs,
        ),
        decoration: BoxDecoration(
          color: component.badge,
          borderRadius: BorderRadius.circular(AppRadiusSpec.field),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.appText.caption
                    .copyWith(color: component.onChipIdle),
              ),
            ),
            const SizedBox(width: AppSpacingSpec.gapXxs),
            Icon(
              AppIcons.chevronRight,
              size: AppSheetSize.categoryIconSize,
              color: component.onChipIdle,
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeField extends StatefulWidget {
  const _TypeField({
    required this.kind,
    required this.initial,
    required this.onChanged,
  });

  final AccountKind kind;
  final AccountType initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_TypeField> createState() => _TypeFieldState();
}

class _TypeFieldState extends State<_TypeField> {
  late AccountType _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial.supports(widget.kind)
        ? widget.initial
        : AccountType.defaultTypeFor(widget.kind);
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: DropdownButton<AccountType>(
          value: _value,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: context.appText.body,
          items: <DropdownMenuItem<AccountType>>[
            for (final AccountType t in AccountType.allowedTypesFor(widget.kind))
              DropdownMenuItem<AccountType>(
                value: t,
                child: Text(t.label),
              ),
          ],
          onChanged: (AccountType? v) {
            if (v == null) return;
            setState(() => _value = v);
            widget.onChanged(v);
          },
        ),
      );
}

/// 转账表单里的「固定端」账户：只读展示当前账户，不提供下拉。
/// 初值由 [SheetFormCustomItem.initialValue] 写进表单值，提交时由
/// [_transfer] 再校验一次，保证「默认端 = 当前账户且不可修改」。
class _FixedAccountField extends StatelessWidget {
  const _FixedAccountField({required this.account});

  final AccountRecord account;

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingSpec.gapSm,
          vertical: AppSpacingSpec.gapXs,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${account.name} · ${MoneyFormat.yuan0(account.balance)}',
                style: context.appText.body,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacingSpec.gapXs),
            Text('', style: context.appText.caption),
          ],
        ),
      );
}

/// 账户下拉（转账 / 还款来源 / 关联还款卡共用）。
/// 【局部状态工作逻辑】内部持有选中 id，变化即上抛；没选时允许为 null，
/// 提交环节会给出「要先选好账户」的明确提示，不静默写库。
class _AccountPickerField extends StatefulWidget {
  const _AccountPickerField({
    required this.accounts,
    required this.hint,
    required this.onChanged,
    this.initialId,
  });

  final List<AccountRecord> accounts;
  final int? initialId;
  final String hint;
  final ValueChanged<Object?> onChanged;

  @override
  State<_AccountPickerField> createState() => _AccountPickerFieldState();
}

class _AccountPickerFieldState extends State<_AccountPickerField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initialId;
  }

  /// DropdownButton 要求 value 必须命中 items 之一，否则 assert 崩。
  /// 归档 / 删除过的关联还款卡可能已不在候选列表里，这里兜成未选。
  int? get _effectiveValue => widget.accounts.any(
        (AccountRecord r) => r.id == _value,
      )
      ? _value
      : null;

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecorations.field(context),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
        child: DropdownButton<int>(
          value: _effectiveValue,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: context.appText.body,
          hint: Text(widget.hint, style: context.appText.caption),
          items: <DropdownMenuItem<int>>[
            for (final AccountRecord r in widget.accounts)
              if (r.id != null)
                DropdownMenuItem<int>(
                  value: r.id,
                  child: Text(
                    '${r.name} · ${MoneyFormat.yuan0(r.balance)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          ],
          onChanged: (int? v) {
            setState(() => _value = v);
            widget.onChanged(v);
          },
        ),
      );
}

/// 账单日 / 还款日的范围校验（信用卡编辑弹层共用的一段抽象校验）。
String? _dayError(String raw, String label) {
  final int? day = int.tryParse(raw.trim());
  if (day == null || day < 1 || day > 31) {
    return '请输入有效的$label（1 ~ 31）';
  }
  return null;
}
