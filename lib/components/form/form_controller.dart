import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/crosscutting/app_error_text.dart';

/// 【所属模块】components/form · 表单状态中心
/// 【实现功能】纯 Dart 可单测；持有 values / errors / submitting，提供 patch / validate / setErrors / reset / snapshotFor，异步校验在控制器层统一 350ms 防抖。
/// 【使用限制】唯一写入口 `patch()`，`values` 返回 Map.unmodifiable；隐藏字段必须清空值与错误；错误清除用 remove 而非 `= null`；dispose 时取消所有 Timer。
/// 【入参与结果】构造收 `fields`（key 必须唯一）；`patch(key, value, {validateNow})` 无返回值；`validate()` 返回 bool；`setErrors(Map<String,String?>)` 忽略未知 key；`snapshotFor(key)` 返回 FieldSnapshot（重载 == 供 Selector 跳过重建）。
/// 【异常与调用方处理】异步校验器抛异常时错误写回 errors 并 notifyListeners，调用方需自行在校验器内部 try/catch 或接受错误文案；`dispose` 后不得再调用 patch。
@immutable
class FieldSnapshot {
  const FieldSnapshot(this.value, this.error, this.visible, this.enabled);
  final dynamic value;
  final String? error;
  final bool visible, enabled;

  @override
  bool operator ==(Object other) =>
      other is FieldSnapshot &&
      other.value == value &&
      other.error == error &&
      other.visible == visible &&
      other.enabled == enabled;

  @override
  int get hashCode => Object.hash(value, error, visible, enabled);
}

class FormController extends ChangeNotifier {
  FormController({required List<FieldConfig> fields})
      : _fields = {for (final f in fields) f.key: f} {
    for (final f in fields) {
      _values[f.key] = f.initialValue;
    }
  }

  final Map<String, FieldConfig> _fields;
  final Map<String, dynamic> _values = <String, dynamic>{};
  final Map<String, String?> _errors = <String, String?>{};
  final Map<String, Timer> _timers = <String, Timer>{};
  bool _submitting = false;
  bool _disposed = false;

  List<FieldConfig> get fields => _fields.values.toList(growable: false);
  Map<String, dynamic> get values => Map.unmodifiable(_values);
  Map<String, String?> get errors => Map.unmodifiable(_errors);
  bool get submitting => _submitting;

  bool _visible(FieldConfig f) => f.visibleWhen?.call(_values) ?? true;
  bool _enabled(FieldConfig f) =>
      f.enabled && (f.enabledWhen?.call(_values) ?? true) && !_submitting;

  FieldSnapshot snapshotFor(String key) {
    final f = _fields[key];
    if (f == null) {
      return const FieldSnapshot(null, null, false, false);
    }
    return FieldSnapshot(
        _values[key], _errors[key], _visible(f), _enabled(f));
  }

  String? _validateOne(FieldConfig f) => f.validate(_values[f.key], _values);

  void _invokeOnChanged(FieldConfig f, dynamic value) {
    f.onChanged?.call(value, Map.unmodifiable(_values), patch);
  }

  void _reconcileDependents() {
    for (final f in _fields.values) {
      if (!_visible(f)) {
        _values[f.key] = null;
        _errors.remove(f.key);
        _timers.remove(f.key)?.cancel();
      }
    }
  }

  void _scheduleAsync(FieldConfig f) {
    if (f.asyncValidators.isEmpty) return;
    _timers.remove(f.key)?.cancel();
    _timers[f.key] = Timer(const Duration(milliseconds: 350), () async {
      if (_disposed) return;
      for (final v in f.asyncValidators) {
        try {
          final e = await v(_values[f.key], Map.unmodifiable(_values));
          if (_disposed) return;
          if (e != null) {
            _errors[f.key] = e;
          } else {
            _errors.remove(f.key);
          }
        } on Object catch (err) {
          // 硬-23：字段错误不走 AppFeedback.message，总闸兜不到，这里必须自己清洗。
          if (!_disposed) _errors[f.key] = AppErrorText.of(err);
        }
      }
      notifyListeners();
    });
  }

  /// 唯一写入口：字段 onChanged 必须走这里。
  void patch(String key, dynamic value, {bool validateNow = false}) {
    if (_disposed) return;
    if (_values[key] == value && !validateNow) return;
    _values[key] = value;
    _invokeOnChanged(_fields[key]!, value);
    if (_errors[key] != null) {
      final err = validateNow ? _validateOne(_fields[key]!) : null;
      if (err == null) {
        _errors.remove(key);
      } else {
        _errors[key] = err;
      }
    }
    _reconcileDependents();
    _scheduleAsync(_fields[key]!);
    notifyListeners();
  }

  /// 只校验当前可见字段。
  bool validate() {
    if (_disposed) return false;
    var ok = true;
    for (final f in _fields.values) {
      if (!_visible(f)) {
        _errors.remove(f.key);
        continue;
      }
      final e = _validateOne(f);
      if (e != null) {
        _errors[f.key] = e;
        ok = false;
      } else {
        _errors.remove(f.key);
      }
    }
    notifyListeners();
    return ok;
  }

  void setErrors(Map<String, String?> serverErrors) {
    if (_disposed) return;
    serverErrors.forEach((key, value) {
      if (!_fields.containsKey(key)) return;
      if (value == null) {
        _errors.remove(key);
      } else {
        _errors[key] = value;
      }
    });
    notifyListeners();
  }

  void reset() {
    if (_disposed) return;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _values
      ..clear()
      ..addEntries(_fields.values.map((f) => MapEntry(f.key, f.initialValue)));
    _errors.clear();
    _submitting = false;
    notifyListeners();
  }

  void setSubmitting(bool v) {
    if (_disposed || _submitting == v) return;
    _submitting = v;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}
