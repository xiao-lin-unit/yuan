part of '../az_cards.dart';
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
    } else if (_kDateDetailCols.contains(c.name) ||
        c.name.endsWith('_at')) {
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
/// 【入参与结果】收一条次表记录与类型策略；返回 `List<AppInfoItem>`。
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
        _kDateDetailCols.contains(col) || col.endsWith('_at')) {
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
