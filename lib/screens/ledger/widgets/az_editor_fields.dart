
import 'package:material_ui/material_ui.dart';

import 'package:yuan/components/components.dart'
    show
        AppIconBadge,
        AppSheetShell,
        SheetCloseButton,
        SheetHeader;

import '../../../database/account/account_record.dart';
import '../../../database/ledger/az_record.dart';
import '../../../service/core/az_type_policy.dart';
import 'package:yuan/components/icons/app_icons.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 资债图标候选：固定矢量图标，选中的是 key（字符串），不是让用户填图标名。
/// 【所属模块】screens/ledger/widgets · 资债表单字段
/// 【实现功能】登记可选图标及其显示名；azIconOf 把数据库里存的 key 还原成 IconData。
/// 【使用限制】只登记 components/icons 已存在的矢量图标；新增图标需同步加一项。
/// 【入参与结果】azIconChoices 为常量表；azIconOf(key) 返回 IconData，未知 key 回落 other。
/// 【异常与调用方处理】不抛异常；调用方不得把返回值写成新的图标资产路径。
const Map<String, IconData> azIconChoices = <String, IconData>{
  'finance': AppIcons.finance,
  'accounts': AppIcons.accounts,
  'property': AppIcons.property,
  'car': AppIcons.car,
  'gift': AppIcons.gift,
  'other': AppIcons.other,
  'housing': AppIcons.housing,
  'rent': AppIcons.rent,
  'schedule': AppIcons.schedule,
  'palette': AppIcons.palette,
  'category': AppIcons.category,
  'ledger': AppIcons.ledger,
};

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
class AzIconField extends StatefulWidget {
  const AzIconField({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final String initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<AzIconField> createState() => _AzIconFieldState();
}

class _AzIconFieldState extends State<AzIconField> {
  late String _value;

  @override
  void initState() {
    super.initState();
    _value = azIconChoices.containsKey(widget.initial)
        ? widget.initial
        : 'other';
  }

  Future<void> _pick(BuildContext context) async {
    final String? picked = await AppSheetShell.show<String>(
      context,
      header: const SheetHeader(
        title: '选择图标',
        centered: true,
        leading: SheetCloseButton(),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacingSpec.gapMd),
        child: GridView.count(
          shrinkWrap: true,
          crossAxisCount: 6,
          mainAxisSpacing: AppSpacingSpec.gapSm,
          crossAxisSpacing: AppSpacingSpec.gapSm,
          children: <Widget>[
            for (final MapEntry<String, IconData> e in azIconChoices.entries)
              GestureDetector(
                onTap: () => Navigator.of(context).pop(e.key),
                child: AppIconBadge(
                  icon: e.value,
                  index: azIconChoices.keys.toList().indexOf(e.key),
                  size: AppSpacingSpec.gapXl + AppSpacingSpec.gapSm,
                ),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _value = picked);
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        AppIconBadge(
          icon: azIconOf(_value),
          index: azIconChoices.keys.toList().indexOf(_value),
        ),
        const SizedBox(width: AppSpacingSpec.gapSm),
        Expanded(
          child: OutlinedButton(
            onPressed: () => _pick(context),
            child: const Text('更换图标'),
          ),
        ),
      ],
    );
  }
}
