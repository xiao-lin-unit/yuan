part of '../az_editor_fields.dart';
IconData azIconOf(String key) => azIconChoices[key] ?? AppIcons.other;

/// 账户选择字段：界面显示账户名，写回账户 id；不选就是 null，不写 0。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】从真实账户列表里选一张卡，供 link_account_id / 默认扣款账户 / 挂载信用卡等外键使用。
/// 【使用限制】调用方必须按 AzFieldSpec.accountKinds 先过滤账户；不得改回 id 文本输入框。
/// 【入参与结果】构造收 accounts / initial / onChanged；用户选择后回写 int?，取消选择回写 null。
/// 【异常与调用方处理】不抛异常；账户列表为空时显示引导文案且不回写值。
class AzAccountField extends StatefulWidget {
  const AzAccountField({
    super.key,
    required this.accounts,
    required this.initial,
    required this.onChanged,
    this.allowEmpty = true,
    this.emptyLabel = '不绑定',
  });

  final List<AccountRecord> accounts;
  final int? initial;
  final ValueChanged<Object?> onChanged;
  final bool allowEmpty;
  final String emptyLabel;

  @override
  State<AzAccountField> createState() => _AzAccountFieldState();
}

class _AzAccountFieldState extends State<AzAccountField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.accounts.any((AccountRecord a) => a.id == widget.initial)
        ? widget.initial
        : (!widget.allowEmpty && widget.accounts.isNotEmpty
            ? widget.accounts.first.id
            : null);
    if (!widget.allowEmpty && _value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(_value);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accounts.isEmpty) {
      return Text(
        '暂无可选账户，请先到「账户」页新建。',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return DropdownButtonHideUnderline(
      child: DropdownButton<int?>(
        value: _value,
        isExpanded: true,
        items: <DropdownMenuItem<int?>>[
          if (widget.allowEmpty)
            DropdownMenuItem<int?>(
              value: null,
              child: Text(widget.emptyLabel),
            ),
          for (final AccountRecord a in widget.accounts)
            DropdownMenuItem<int?>(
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

/// 抵押资产选择字段：只列允许类别的资产，界面显示名称，写回资产 id。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】给贷款的 link_asset_id 选一条真实资产（房产 / 车辆），不暴露数字 id。
/// 【使用限制】调用方按 AzFieldSpec.assetKinds 过滤；资产列表为空时不回写。
/// 【入参与结果】构造收 assets / initial / onChanged；回写 int?。
/// 【异常与调用方处理】不抛异常；找不到初值对应资产时按「未选」展示。
class AzAssetField extends StatefulWidget {
  const AzAssetField({
    super.key,
    required this.assets,
    required this.initial,
    required this.onChanged,
  });

  final List<AzRecord> assets;
  final int? initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<AzAssetField> createState() => _AzAssetFieldState();
}

class _AzAssetFieldState extends State<AzAssetField> {
  int? _value;

  @override
  void initState() {
    super.initState();
    _value = widget.assets.any((AzRecord r) => r.id == widget.initial)
        ? widget.initial
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.assets.isEmpty) {
      return Text(
        '暂无可抵押的房产或车辆。',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return DropdownButtonHideUnderline(
      child: DropdownButton<int?>(
        value: _value,
        isExpanded: true,
        items: <DropdownMenuItem<int?>>[
          const DropdownMenuItem<int?>(value: null, child: Text('不指定')),
          for (final AzRecord r in widget.assets)
            DropdownMenuItem<int?>(
              value: r.id,
              child: Text(
                r.text('name').isEmpty ? '未命名' : r.text('name'),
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
}

/// 日期字段：点选系统日历，显示 YYYY-MM-DD，写库用当日 0 点毫秒。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】把时间戳列变成日期选择器，支持清空。
/// 【使用限制】firstDate / lastDate 覆盖 100 年；清空回写 null，由收集层写 0 或 NULL。
/// 【入参与结果】构造收 initial（毫秒或 null）与 onChanged；回写 int 毫秒或 null。
/// 【异常与调用方处理】showDatePicker 的 context 失效会抛异常，由调用方 try/catch；本控件不吞。