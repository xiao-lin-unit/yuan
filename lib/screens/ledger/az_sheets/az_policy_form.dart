part of '../az_sheets.dart';
AzRecord? _findMain(AzData data, String side, int id) {
  final List<AzRecord> all = side == 'asset' ? data.assets : data.liabilities;
  for (final AzRecord r in all) {
    if (r.id == id) return r;
  }
  return null;
}

/// 策略字段 → 声明式表单项。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】按 AzFieldKind 分派控件：金额/整数/百分数走数字输入，日期走日历，外键走选择器，图标走网格。
/// 【使用限制】account 字段必须按 accountKinds 过滤真实账户；asset 字段必须按 assetKinds 过滤真实资产；不得退回文本输入。
/// 【入参与结果】收策略 / 主表与次表已有记录 / 账户列表 / 资产列表；返回 `List<SheetFormItem>`。
/// 【异常与调用方处理】不抛异常；未登记种类按穷尽 switch 在编译期报错。
List<SheetFormItem> _policyItems(
  AzTypePolicy policy,
  AzRecord? main,
  AzRecord? sub,
  List<AccountRecord> accounts,
  List<AzRecord> assets, {
  required bool allowDebit,
  required String debitLabel,
  required AzEntryMode? mode,
  required bool debitModeOn,
  required ValueChanged<bool> onDebitChanged,
  required Map<String, bool> toggleValues,
  required void Function(String key, bool value) onToggleChanged,
}) {
  final List<SheetFormItem> items = <SheetFormItem>[];
  // 备注是次要内容，统一放最后，与账户侧表单「先主后次」同一口径；
  // 策略里 note 的登记顺序不动，只在渲染时排到当前模式可见字段末尾。
  // 条件显隐与值收集共用一份判据：声明了 visibleWhenToggle 的字段，
  // 只在那个 toggle 为「是」时进表单；关闭时连草稿都不写，杜绝缓存旧值。
  bool fieldVisible(AzFieldSpec f) =>
      f.showsIn(mode) &&
      (f.visibleWhenToggle == null ||
          (toggleValues[f.visibleWhenToggle] ?? false));
  final List<AzFieldSpec> visible = <AzFieldSpec>[
    for (final AzFieldSpec f in policy.fields)
      if (fieldVisible(f) && f.column != 'note') f,
    for (final AzFieldSpec f in policy.fields)
      if (fieldVisible(f) && f.column == 'note') f,
  ];
  // 历史补录（股票 / 基金不扣款）时起始日期就是实际入手日，必须填；
  // 其余情形按创建默认当天，选填。文案与必填都由这一个判断收口。
  final bool isBackfill =
      mode == AzEntryMode.backfill && policy.buyMode != null;
  for (final AzFieldSpec f in visible) {
    final AzRecord? r = f.onMain ? main : sub;
    final Object? initial = _initialOf(f, r, policy);
    final bool isStartDate = f.column == 'start_date';
    final String label =
        isStartDate && isBackfill ? '入手日期' : f.label;
    final bool fieldRequired =
        isStartDate && isBackfill ? true : f.required;
    switch (f.kind) {
      case AzFieldKind.text:
      case AzFieldKind.money:
      case AzFieldKind.integer:
      case AzFieldKind.percent:
        items.add(SheetFormSingleLineTextItem(
          key: f.column,
          label: label,
          isRequired: fieldRequired,
          initialValue: initial is String ? initial : '',
          showClearButton: true,
          keyboardType: f.kind == AzFieldKind.text
              ? null
              : const TextInputType.numberWithOptions(decimal: true),
          validator: _validatorOf(f),
        ));
        break;
      case AzFieldKind.multiline:
        items.add(SheetFormMultiLineTextItem(
          key: f.column,
          label: label,
          isRequired: fieldRequired,
          initialValue: initial is String ? initial : '',
          minLines: 2,
          maxLines: 3,
          showCounter: false,
        ));
        break;
      case AzFieldKind.toggle:
        items.add(SheetFormToggleItem(
          key: f.column,
          label: label,
          isRequired: fieldRequired,
          initialValue: initial == true,
          onChanged: (bool v) => onToggleChanged(f.column, v),
        ));
        break;
      case AzFieldKind.choice:
        {
          final String choiceInitial = initial is String
              ? initial
              : (f.options.isEmpty ? '' : f.options.first.value);
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: fieldRequired,
            initialValue: choiceInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzChoiceField(
              options: f.options,
              initial: choiceInitial,
              onChanged: onChanged,
            ),
          ));
          break;
        }
      case AzFieldKind.date:
        {
          final int? dateInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: fieldRequired,
            initialValue: dateInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzDateField(initial: dateInitial, onChanged: onChanged),
          ));
          break;
        }
      case AzFieldKind.account:
        {
          final List<AccountRecord> accountScoped = f.accountKinds.isEmpty
              ? accounts
              : accounts
                  .where((AccountRecord a) =>
                      f.accountKinds.contains(a.kind.dbValue))
                  .toList(growable: false);
          final int? accountInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: fieldRequired,
            initialValue: accountInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzAccountField(
              accounts: accountScoped,
              initial: accountInitial,
              onChanged: onChanged,
              allowEmpty: !f.required,
            ),
          ));
          break;
        }
      case AzFieldKind.asset:
        {
          final List<AzRecord> assetScoped = f.assetKinds.isEmpty
              ? assets
              : assets
                  .where((AzRecord a) =>
                      f.assetKinds.contains(a.text('asset_class')))
                  .toList(growable: false);
          final int? assetInitial = initial is int ? initial : null;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: fieldRequired,
            initialValue: assetInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzAssetField(
              assets: assetScoped,
              initial: assetInitial,
              onChanged: onChanged,
            ),
          ));
          break;
        }
      case AzFieldKind.icon:
        {
          final String iconInitial =
              initial is String ? initial : policy.iconKey;
          items.add(SheetFormCustomItem(
            key: f.column,
            label: label,
            isRequired: fieldRequired,
            initialValue: iconInitial,
            builder: (BuildContext ctx, ValueChanged<Object?> onChanged) =>
                AzIconField(initial: iconInitial, onChanged: onChanged),
          ));
          break;
        }
    }
    // 开关紧跟「绑定账户」下方：位置由策略的 debitAccountColumn 决定，
    // 页面不按类型 code 写 if/else。
    if (allowDebit && f.column == policy.debitAccountColumn) {
      items.add(SheetFormToggleItem(
        key: _kDebitKey,
        label: debitLabel,
        initialValue: debitModeOn,
        onChanged: onDebitChanged,
        infoMessage: policy.buyMode?.debitTip,
      ));
    }
  }
  return items;
}

/// 扣款金额在界面上怎么称呼：优先用该列表单字段的 label，
/// 汇总列（total_cost）不在 fields 里就退回类型的金额口径。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】给「是否扣款」开关生成不误导的金额文案（房产说「购入金额」而不是「当前估值」）。
/// 【使用限制】只读；不抛异常。
/// 【入参与结果】收策略；返回 String。
/// 【异常与调用方处理】不抛异常；无匹配字段时返回 amountLabel。
String _debitAmountLabel(AzTypePolicy policy) {
  final String? fromBuy = policy.buyMode?.debitAmountLabel;
  if (fromBuy != null) return fromBuy;
  for (final AzFieldSpec f in policy.fields) {
    if (f.column == policy.debitAmountColumn) return f.label;
  }
  return policy.amountLabel;
}

/// 已有记录 → 控件初值；新建时取策略默认值（起始日取今天）。
Object? _initialOf(AzFieldSpec f, AzRecord? r, AzTypePolicy policy) {
  if (r == null) {
    return switch (f.kind) {
      AzFieldKind.toggle => f.defaultValue == '1',
      AzFieldKind.icon => f.defaultValue ?? policy.iconKey,
      AzFieldKind.choice =>
        f.defaultValue ?? (f.options.isEmpty ? '' : f.options.first.value),
      AzFieldKind.date => _defaultMs(f.column),
      AzFieldKind.account || AzFieldKind.asset => null,
      AzFieldKind.text ||
      AzFieldKind.multiline ||
      AzFieldKind.money ||
      AzFieldKind.integer ||
      AzFieldKind.percent =>
        f.defaultValue ?? '',
    };
  }
  return switch (f.kind) {
    AzFieldKind.date =>
      r.intOf(f.column) > 0 ? r.intOf(f.column) : null,
    AzFieldKind.account || AzFieldKind.asset =>
      r.intOf(f.column) > 0 ? r.intOf(f.column) : null,
    AzFieldKind.toggle => r.intOf(f.column) == 1,
    AzFieldKind.percent => _percentText(r.money(f.column)),
    AzFieldKind.integer => r.intOf(f.column) == 0
        ? (f.defaultValue ?? '')
        : r.intOf(f.column).toString(),
    AzFieldKind.icon => r.text(f.column).isEmpty ||
            !azIconChoices.containsKey(r.text(f.column))
        ? policy.iconKey
        : r.text(f.column),
    AzFieldKind.text ||
    AzFieldKind.multiline ||
    AzFieldKind.money ||
    AzFieldKind.choice =>
      r.text(f.column),
  };
}

/// 「起始 / 借出 / 购入」默认今天；到期日默认不选，避免填出一个假的到期时间。
int? _defaultMs(String column) {
  if (column != 'start_date' &&
      column != 'lent_at' &&
      column != 'bought_at') {
    return null;
  }
  final DateTime now = DateTime.now();
  return DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
}

/// 小数 0.05 → 界面上的 5；去掉尾部多余的零。
String _percentText(double v) {
  final String s = (v * 100).toStringAsFixed(4);
  return s.contains('.')
      ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : s;
}

/// 必填与格式校验：名称非空、必填金额大于 0、百分数不小于 0、整数为非负整数。
/// 表单即时查重：同类型 + 同代码已存在就拒绝新增（软删行已被 loadAll 过滤）。
/// 归档行给恢复路径，未归档行引导到该资产下再次买入；写入口另有事务内断言兜底。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】从内存快照查重，只做即时提示，不写库。
/// 【使用限制】只对 codeUnique=true 的类型调用；编辑态不做这一步（写入口排除自身后校验）。
/// 【入参与结果】收 data / spec / 已 trim 的 code；无返回值，命中即抛 ArgumentError。
/// 【异常与调用方处理】命中抛 ArgumentError，FormSheetContent 保留弹窗并提示。
void _assertCodeUniqueInMemory(AzData data, AzTypeSpec spec, String code) {
  for (final AzRecord r in data.rowsOf(spec.subTable)) {
    if (r.text('code').trim() != code) continue;
    final int id = r.intOf('asset_id');
    if (id <= 0) continue;
    AzRecord? main;
    for (final AzRecord m in data.assets) {
      if (m.id == id && m.text('asset_class') == spec.code) {
        main = m;
        break;
      }
    }
    // 主表已软删 / 不属于本类型：不占位。
    if (main == null) continue;
    final String name =
        main.text('name').isEmpty ? '该记录' : main.text('name');
    if (main.boolOf('archived')) {
      throw ArgumentError('代码 $code 对应的「$name」已归档，'
          '可在首页「已归档资产」恢复后继续买入，不需要新增');
    }
    throw ArgumentError(
        '代码 $code 已有「$name」，请到该资产下再次买入，不能用新增');
  }
}

String? Function(String)? _validatorOf(AzFieldSpec f) {
  return (String v) {
    final String s = v.trim();
    if (f.required && s.isEmpty) return '${f.label}必填';
    if (s.isEmpty) return null;
    if (f.kind == AzFieldKind.money || f.kind == AzFieldKind.percent) {
      final double? d = double.tryParse(s);
      if (d == null || d < 0) return '请填不小于 0 的数字';
      if (f.required && f.kind == AzFieldKind.money && d <= 0) {
        return '${f.label}必须大于 0';
      }
      // 留空写 NULL 的列，填了值就必须 > 0，否则照样触发 CHECK 约束。
      if (f.emptyAsNull && f.kind == AzFieldKind.money && d <= 0) {
        return '${f.label}须大于 0，或留空';
      }
      return null;
    }
    if (f.kind == AzFieldKind.integer) {
      final int? i = int.tryParse(s);
      if (i == null || i < 0) return '请填非负整数';
    }
    return null;
  };
}

/// 表单值 → 写库 Map：按字段所属表分成主表 / 次表两份。
/// 【所属模块】screens/ledger · 新增表单
/// 【实现功能】金额写 String、整数写 int、百分数 /100 写 REAL、日期写毫秒、外键写 id 或 null、开关写 0/1；emptyAsNull 列留空写 NULL；按 mode 只收集已显示的字段。
/// 【使用限制】不在这里做业务计算；判别列与系统列由 AzWriteController 补，不得出现在本方法返回值里。
/// 【入参与结果】收策略与表单值；返回 AzEntryDraft。
/// 【异常与调用方处理】不抛异常；非法数字按 0 / '0' 兜底，由业务层拒绝保存。
AzEntryDraft _collectPolicy(
  AzTypePolicy policy,
  SheetFormValues values, {
  bool debitFromAccount = false,
  AzEntryMode? mode,
}) {
  final Map<String, Object?> main = <String, Object?>{};
  final Map<String, Object?> sub = <String, Object?>{};
  // 只收集当前模式下真正出现过的字段；没显示的列不写，DDL DEFAULT 生效。
  for (final AzFieldSpec f in policy.fields) {
    if (!f.showsIn(mode)) continue;
    // 与 _policyItems 同一判据：依赖的 toggle 未开启时，该列根本不进 draft。
    // 例：是否有抵押 = 否 → link_asset_id 不写，DDL 可空列落 NULL（不指定）。
    if (f.visibleWhenToggle != null &&
        !values.flag(f.visibleWhenToggle!)) {
      continue;
    }
    final Map<String, Object?> target = f.onMain ? main : sub;
    final Object? raw = values.raw(f.column);
    final String text = values.text(f.column).trim();
    switch (f.kind) {
      case AzFieldKind.percent:
        final double? d = double.tryParse(text);
        target[f.column] = d == null ? 0.0 : d / 100.0;
        break;
      case AzFieldKind.date:
        target[f.column] = raw is int ? raw : 0;
        break;
      case AzFieldKind.account:
      case AzFieldKind.asset:
        target[f.column] = raw is int ? raw : null;
        break;
      case AzFieldKind.toggle:
        target[f.column] = values.flag(f.column) ? 1 : 0;
        break;
      case AzFieldKind.integer:
        target[f.column] = int.tryParse(text) ?? 0;
        break;
      case AzFieldKind.money:
        // DDL「可空但必须 > 0」的列：留空写 NULL 才合法，写 '0' 会被 CHECK 拒绝。
        target[f.column] = text.isEmpty
            ? (f.emptyAsNull ? null : '0')
            : text;
        break;
      case AzFieldKind.choice:
        target[f.column] = text.isEmpty
            ? (f.defaultValue ??
                (f.options.isEmpty ? '' : f.options.first.value))
            : text;
        break;
      case AzFieldKind.icon:
        target[f.column] =
            text.isEmpty ? (f.defaultValue ?? policy.iconKey) : text;
        break;
      case AzFieldKind.text:
      case AzFieldKind.multiline:
        target[f.column] = text;
        break;
    }
  }
  return AzEntryDraft(
    mainValues: main,
    subValues: sub,
    debitFromAccount: debitFromAccount,
  );
}
