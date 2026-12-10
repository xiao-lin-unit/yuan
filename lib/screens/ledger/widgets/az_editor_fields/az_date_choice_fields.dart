part of '../az_editor_fields.dart';
class AzDateField extends StatefulWidget {
  const AzDateField({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final int? initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<AzDateField> createState() => _AzDateFieldState();
}

class _AzDateFieldState extends State<AzDateField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = (widget.initial ?? 0) > 0 ? widget.initial : null;
  }

  String _label(int? ms) {
    if (ms == null || ms <= 0) return '选择日期';
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pick(BuildContext context) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _value == null
          ? now
          : DateTime.fromMillisecondsSinceEpoch(_value!),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year + 20),
    );
    if (picked == null) return;
    final int ms = DateTime(picked.year, picked.month, picked.day)
        .millisecondsSinceEpoch;
    setState(() => _value = ms);
    widget.onChanged(ms);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: InkWell(
            onTap: () => _pick(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacingSpec.gapXs,
              ),
              child: Text(
                _label(_value),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ),
        if (_value != null)
          IconButton(
            icon: const Icon(AppIcons.clear),
            tooltip: '清空',
            onPressed: () {
              setState(() => _value = null);
              widget.onChanged(null);
            },
          ),
      ],
    );
  }
}

/// 枚举字段：界面显示中文，写回英文 code。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】渲染 choice 字段的下拉，选项来自 AzFieldSpec.options。
/// 【使用限制】options 为空时不渲染；初值不在选项内时取第一项并回写。
/// 【入参与结果】构造收 options / initial / onChanged；回写 String code。
/// 【异常与调用方处理】不抛异常；调用方需保证 code 在目标列允许范围内。
class AzChoiceField extends StatefulWidget {
  const AzChoiceField({
    super.key,
    required this.options,
    required this.initial,
    required this.onChanged,
  });

  final List<AzChoiceOption> options;
  final String initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<AzChoiceField> createState() => _AzChoiceFieldState();
}

class _AzChoiceFieldState extends State<AzChoiceField> {
  late String _value;

  @override
  void initState() {
    super.initState();
    _value = widget.options.any((AzChoiceOption o) => o.value == widget.initial)
        ? widget.initial
        : (widget.options.isEmpty ? '' : widget.options.first.value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) return const SizedBox.shrink();
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _value,
        isExpanded: true,
        items: <DropdownMenuItem<String>>[
          for (final AzChoiceOption o in widget.options)
            DropdownMenuItem<String>(value: o.value, child: Text(o.label)),
        ],
        onChanged: (String? v) {
          if (v == null) return;
          setState(() => _value = v);
          widget.onChanged(v);
        },
      ),
    );
  }
}

/// 图标字段：点开网格选一个矢量图标，写回 key 字符串。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】展示当前图标并提供图标选择弹层，样式与分类新增的图标网格同源。
/// 【使用限制】只从 azIconChoices 取图标；不读取用户输入的文件名。
/// 【入参与结果】构造收 initial / onChanged；回写 String key。
/// 【异常与调用方处理】弹层被取消时不回写；AppSheetShell 异常由调用方处理。