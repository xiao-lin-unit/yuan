import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/components.dart'
    show
        AppIcons,
        CategoryPick,
        CategoryPickerSheetContent;
import 'package:yuan/database/account/account_record.dart';
import 'package:yuan/database/category/category_record.dart';
import 'package:yuan/service/account/account_controller.dart';
import 'package:yuan/service/category/category_controller.dart';
import 'package:yuan/styles/spec/app_spec.dart';
import 'package:yuan/components/tokens/app_metrics.dart';

/// 收支弹层私有的字段零件（不复用资债的 Az* 字段，也不抽公共业务组件）。
/// 三者都只把值通过 `ValueChanged<Object?>` 回写给公共表单组件，
/// 不写库、不持有业务状态之外的东西。

/// 分类候选：从 CategoryController 按 kind 取可见分类，映射成公共
/// CategoryPick（图标语言与分类管理页一致），收支两侧各取各的。
List<CategoryPick<Object>> flowCategoryPicks(
  BuildContext context,
  CategoryKind kind,
) =>
    context
        .read<CategoryController>()
        .visible(kind)
        .map((CategoryRecord c) => CategoryPick<Object>(
              value: c.id ?? 0,
              label: c.name,
              icon: c.icon.kind == CategoryIconKind.icon
                  ? AppIcons.categoryIcon(c.icon.value)
                  : null,
              image: c.icon.imageRef,
              fallbackText: c.name.isEmpty ? '·' : c.name.substring(0, 1),
            ))
        .toList(growable: false);

/// 分类单选字段：点开公共单选选择器，显示当前分类名，回写分类 id。
class FlowCategoryField extends StatefulWidget {
  const FlowCategoryField({
    super.key,
    required this.kind,
    required this.initial,
    required this.onChanged,
  });

  final CategoryKind kind;
  final int? initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<FlowCategoryField> createState() => _FlowCategoryFieldState();
}

class _FlowCategoryFieldState extends State<FlowCategoryField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final List<CategoryPick<Object>> picks =
        flowCategoryPicks(context, widget.kind);
    String label = '选择分类';
    for (final CategoryPick<Object> p in picks) {
      if (p.value == _value) {
        label = p.label;
        break;
      }
    }
    return InkWell(
      onTap: () async {
        final Object? picked = await CategoryPickerSheetContent.showOne<Object>(
          context,
          items: picks,
          initialSelected: _value == null ? <Object>{} : <Object>{_value!},
          title: widget.kind == CategoryKind.expense
              ? '选择支出分类'
              : '选择收入分类',
        );
        if (picked == null) return;
        setState(() => _value = picked as int?);
        widget.onChanged(picked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapXs),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label)),
            const Icon(AppIcons.chevronRight, size: AppIconSize.sm),
          ],
        ),
      ),
    );
  }
}

/// 账户选择字段：显示账户名，回写账户 id；候选由调用方按类别过滤好。
class FlowAccountField extends StatefulWidget {
  const FlowAccountField({
    super.key,
    required this.accounts,
    required this.initial,
    required this.onChanged,
  });

  final List<AccountRecord> accounts;
  final int? initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<FlowAccountField> createState() => _FlowAccountFieldState();
}

class _FlowAccountFieldState extends State<FlowAccountField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
    if (_value == null && widget.accounts.isNotEmpty) {
      _value = widget.accounts.first.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(_value);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accounts.isEmpty) {
      return const Text('暂无可选账户，请先到「账户」页新建。');
    }
    return DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: _value,
        isExpanded: true,
        items: <DropdownMenuItem<int>>[
          for (final AccountRecord a in widget.accounts)
            if (a.id != null)
              DropdownMenuItem<int>(
                value: a.id,
                child: Text(a.name, overflow: TextOverflow.ellipsis),
              ),
        ],
        onChanged: (int? v) {
          setState(() => _value = v);
          widget.onChanged(v);
        },
      ),
    );
  }
}

/// 日期字段：显示 yyyy-MM-dd，回写毫秒时间戳。
class FlowDateField extends StatefulWidget {
  const FlowDateField({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final int initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<FlowDateField> createState() => _FlowDateFieldState();
}

class _FlowDateFieldState extends State<FlowDateField> {
  late int _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  String _label(int ms) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final DateTime now = DateTime.now();
        final DateTime? picked = await showDatePicker(
          context: context,
          initialDate: DateTime.fromMillisecondsSinceEpoch(_value),
          firstDate: DateTime(now.year - 20),
          lastDate: DateTime(now.year + 1),
        );
        if (picked == null) return;
        final int ms = DateTime(picked.year, picked.month, picked.day)
            .millisecondsSinceEpoch;
        setState(() => _value = ms);
        widget.onChanged(ms);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacingSpec.gapXs),
        child: Text(_label(_value)),
      ),
    );
  }
}
