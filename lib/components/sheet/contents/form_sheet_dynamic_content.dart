import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:yuan/components/sheet/parts/sheet_buttons.dart';
import 'package:yuan/components/sheet/parts/sheet_inputs.dart';
import 'package:yuan/components/sheet/parts/sheet_primitives.dart';
import 'package:yuan/components/sheet/parts/sheet_selectors.dart';
import 'package:yuan/components/sheet/sheet_form_items.dart';
import 'package:yuan/components/sheet/sheet_models.dart';
import 'package:yuan/styles/sheet_tokens.dart';
import 'package:yuan/styles/theme_tokens.dart';
import 'package:yuan/components/components.dart'
    show AppDivider, AppErrorText, AppFeedback, AppInfoTip;
import 'package:yuan/styles/spec/app_spec.dart';

/// 动态表单顶栏「保存」按钮的触发器（与 FormSheetController 同构）。
///
/// 为什么单独一份：`FormSheetController._submit` 是 library 私有字段，
/// 跨 library 访问不到；本组件是复制 [FormSheetContent] 得到的独立公共组件，
/// 不能改原组件，所以自带一个同构句柄，工作逻辑完全一致（3 步）：
///   1. 调用方 new 一个 controller，同一实例传给 header 的保存按钮与
///      [FormSheetDynamicContent.controller]；
///   2. initState 把内部 `_submit` 挂到 `controller._submit`，dispose 置空；
///   3. 点按钮 → `submit()` → 内部走原来的 await 提交链路。
/// 【所属模块】components/sheet · 动态表单
/// 【实现功能】把静态 header 的点击接到内容组件内部的提交方法。
/// 【使用限制】未传 controller 或组件已销毁时 submit 是空操作，不会崩。
/// 【入参与结果】构造无参；`submit()` 返回 void，内部用 unawaited 走异步链路。
/// 【异常与调用方处理】不抛异常；提交异常由内容组件提示并保留弹窗。
class FormSheetDynamicController {
  VoidCallback? _submit;

  void submit() => _submit?.call();
}

/// 一行「实时构成」声明：在 [afterKey] 那一项之后插入 [builder] 的结果。
///
/// [builder] 每次 rebuild 都拿到**当前**表单值（`SheetFormValues`），
/// 文本项的输入变化也会触发 rebuild（本组件给 TextEditingController 挂了
/// listener），所以构成行是跟着输入走的，不是提交时的一次性说明。
/// 【所属模块】components/sheet · 动态表单
/// 【实现功能】描述动态行的插入位置与内容构造方式，供 FormSheetDynamicContent 在 build 时求值。
/// 【使用限制】afterKey 必须是 items 里存在的 key；builder 只做展示、不得写值或调接口。
/// 【入参与结果】构造收 afterKey / builder；build 时返回 Widget。
/// 【异常与调用方处理】不抛异常；afterKey 未命中时该行不渲染。
class SheetFormDynamicRow {
  const SheetFormDynamicRow({
    required this.afterKey,
    required this.builder,
  });

  final String afterKey;
  final Widget Function(SheetFormValues values) builder;
}

/// 构成行的一段（label + 金额），金额单位元。
/// 【所属模块】components/sheet · 动态表单
/// 【实现功能】承载一段构成文案与金额，交给 SheetBreakdownRow 拼成等式。
/// 【使用限制】不可变；只作展示数据，不参与值收集。
/// 【入参与结果】构造收 label / amount；消费方只读。
/// 【异常与调用方处理】不抛异常。
class SheetBreakdownPart {
  const SheetBreakdownPart(this.label, this.amount);

  final String label;
  final double amount;
}

/// 金额构成行：把「总额 = 各项之和」摆成可核对的一行小字，差额有异时追加提示。
///
/// 样式全部走规格层：字号 `SheetText.caption`、留白 `AppSheetSize.itemGap`、
/// 警示色 `context.tokens.warning`，不写死颜色与尺寸。
/// 【所属模块】components/sheet · 动态表单
/// 【实现功能】渲染「总额 X = 甲 A + 乙 B + …」等式，warning 非空时在其下用警示色补一行。
/// 【使用限制】只做展示；parts 为空时只显示总额；不负责任何校验与写值。
/// 【入参与结果】收 total / totalLabel / parts / 可选 warning；返回 StatelessWidget。
/// 【异常与调用方处理】不抛异常；金额一律按两位小数格式化。
class SheetBreakdownRow extends StatelessWidget {
  const SheetBreakdownRow({
    super.key,
    required this.totalLabel,
    required this.total,
    required this.parts,
    this.hint,
    this.warning,
  });

  final String totalLabel;
  final double total;
  final List<SheetBreakdownPart> parts;

  /// 口径说明 / 参考值，用普通说明色。
  final String? hint;

  /// 差额等需要用户留意的提示，用警示色。
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final String head = '$totalLabel ${total.toStringAsFixed(2)}';
    final String body = parts
        .map((SheetBreakdownPart p) =>
            '${p.label} ${p.amount.toStringAsFixed(2)}')
        .join(' + ');
    final TextStyle caption = SheetText.of(context).caption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          body.isEmpty ? head : '$head = $body',
          style: caption,
        ),
        if (hint != null) ...<Widget>[
          const SizedBox(height: AppSheetSize.itemGap),
          Text(hint!, style: caption),
        ],
        if (warning != null) ...<Widget>[
          const SizedBox(height: AppSheetSize.itemGap),
          Text(
            warning!,
            style: caption.copyWith(color: context.tokens.warning),
          ),
        ],
      ],
    );
  }
}

/// 「带实时构成行与条件显隐」的公共表单组件。
///
/// 由 [FormSheetContent] 复制而来，**原组件一行未改**。差异只有四处：
///   1. 自带 [FormSheetDynamicController]（跨 library 私有字段问题，见其注释）；
///   2. [dynamicRows]：在指定表单项之后插入随输入实时重算的说明行，可挂多处；
///   3. [hiddenKeys]：按当前值算「本次不渲染、也不进提交值」的项，
///      显隐与值收集共用一份判据，关闭时连草稿都不写（与资产侧
///      `visibleWhenToggle` 三道锁同一口径）；
///   4. 给每个 TextEditingController 挂 listener，输入时 setState 触发
///      2 / 3 重算（原组件只有开关 / 自定义项走 _setValue）。
///
/// 其余职责边界、提交语义、样式来源与 [FormSheetContent] 完全一致：
/// 遍历 items、按控件类型分发、管理 controller 与值、校验、防连点提交、
/// 成功才 `SheetActions.close`；使用方只传 [SheetFormItem] 声明，不写样式。
/// 【所属模块】components/sheet · 动态表单
/// 【实现功能】在原公共表单能力上提供实时构成行与按值条件显隐，值收集与校验仍由本组件统一负责。
/// 【使用限制】items 的 key 必须唯一；hiddenKeys / dynamicRows 的 builder 不得有副作用；提交仍走 FormSheetDynamicController 或底部按钮。
/// 【入参与结果】构造收 items / 可选 dynamicRows / hiddenKeys / controller 等；build 返回 Form。
/// 【异常与调用方处理】提交异常提示并保留弹窗；builder 抛异常由调用方自行保证不发生。
class FormSheetDynamicContent extends StatefulWidget {
  const FormSheetDynamicContent({
    super.key,
    required this.items,
    this.dynamicRows = const <SheetFormDynamicRow>[],
    this.hiddenKeys,
    this.submitLabel = '提交修改',
    this.submit = false,
    this.onSubmit,
    this.loading = false,
    this.controller,
  });

  /// 表单项声明（label + 控件类型 + 配置），顺序即渲染顺序。
  final List<SheetFormItem> items;

  /// 实时说明行；空列表时与原组件完全一致。
  final List<SheetFormDynamicRow> dynamicRows;

  /// 按当前值算「本次隐藏」的 key 集合；隐藏项不渲染、不进提交值。
  final Set<String> Function(SheetFormValues values)? hiddenKeys;

  final String submitLabel;
  final Future<void> Function(SheetFormValues values)? onSubmit;
  final bool loading;
  final FormSheetDynamicController? controller;
  final bool submit;

  @override
  State<FormSheetDynamicContent> createState() =>
      _FormSheetDynamicContentState();
}

class _FormSheetDynamicContentState extends State<FormSheetDynamicContent> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final Map<String, Object?> _values = <String, Object?>{};

  bool _saving = false;

  bool get _busy => _saving || widget.loading;

  @override
  void initState() {
    super.initState();
    _resetFromItems();
    widget.controller?._submit = () => unawaited(_submit());
  }

  @override
  void didUpdateWidget(covariant FormSheetDynamicContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._submit = null;
      widget.controller?._submit = () => unawaited(_submit());
    }
    // 字段集合变了：只清理消失的项、只给新出现的项建初值，
    // 仍存在的 key 保留用户已输入内容。
    if (!_sameItemKeys(oldWidget.items, widget.items)) {
      final Set<String> nextKeys = widget.items
          .map((SheetFormItem i) => i.key)
          .toSet();
      final List<String> stale = _controllers.keys
          .where((String k) => !nextKeys.contains(k))
          .toList(growable: false);
      for (final String k in stale) {
        final TextEditingController? c = _controllers.remove(k);
        if (c == null) continue;
        c
          ..removeListener(_onFieldChanged)
          ..dispose();
      }
      _values.removeWhere((String k, Object? _) => !nextKeys.contains(k));
      for (final SheetFormItem item in widget.items) {
        if (_controllers.containsKey(item.key) ||
            _values.containsKey(item.key)) {
          continue;
        }
        _initItem(item);
      }
    }
  }

  static bool _sameItemKeys(List<SheetFormItem> a, List<SheetFormItem> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].key != b[i].key) return false;
    }
    return true;
  }

  /// 文本项输入时的刷新钩子：构成行与条件显隐都依赖当前文本值，
  /// 而 TextEditingController 自己不会触发 State.setState。
  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  void _resetFromItems() {
    for (final SheetFormItem item in widget.items) {
      _initItem(item);
    }
  }

  void _initItem(SheetFormItem item) {
    switch (item) {
      case SheetFormSingleLineTextItem(
          :final String key,
          :final String initialValue
        ):
        _controllers[key] = TextEditingController(text: initialValue)
          ..addListener(_onFieldChanged);
      case SheetFormMultiLineTextItem(
          :final String key,
          :final String initialValue
        ):
        _controllers[key] = TextEditingController(text: initialValue)
          ..addListener(_onFieldChanged);
      case SheetFormAvatarItem(:final String key, :final Object? initialValue):
        _values[key] = initialValue;
      case SheetFormTagsItem(:final String key, :final Set<Object> initialSelected):
        _values[key] = Set<Object>.of(initialSelected);
      case SheetFormToggleItem(:final String key, :final bool initialValue):
        _values[key] = initialValue;
      case SheetFormCustomItem(
          :final String key,
          :final Object? initialValue
        ):
        _values[key] = initialValue;
      case SheetFormNoteItem(:final String key):
        _values[key] = null;
    }
  }

  @override
  void dispose() {
    widget.controller?._submit = null;
    for (final c in _controllers.values) {
      c
        ..removeListener(_onFieldChanged)
        ..dispose();
    }
    super.dispose();
  }

  // ── 值收集 ────────────────────────────────────────────────────
  /// 全部项的原始快照（不过滤隐藏项），专供 hiddenKeys / dynamicRows 求值。
  SheetFormValues _snapshot() {
    final map = <String, Object?>{};
    for (final item in widget.items) {
      switch (item) {
        case SheetFormSingleLineTextItem(
            :final String key,
            :final String initialValue
          ):
          map[key] = _controllers[key]?.text ?? initialValue;
        case SheetFormMultiLineTextItem(
            :final String key,
            :final String initialValue
          ):
          map[key] = _controllers[key]?.text ?? initialValue;
        case SheetFormAvatarItem(:final String key):
          map[key] = _values[key];
        case SheetFormTagsItem(:final String key):
          final v = _values[key];
          map[key] = v is Set<Object> ? Set<Object>.of(v) : <Object>{};
        case SheetFormToggleItem(:final String key, :final bool initialValue):
          map[key] = _values[key] is bool ? _values[key] : initialValue;
        case SheetFormCustomItem(:final String key):
          map[key] = _values[key];
        case SheetFormNoteItem(:final String key):
          map[key] = _values[key];
      }
    }
    return SheetFormValues(map);
  }

  /// 显隐判据与值收集共用同一份 hidden 集合：隐藏项连草稿都不写。
  Set<String> _hidden() =>
      widget.hiddenKeys?.call(_snapshot()) ?? const <String>{};

  SheetFormValues _collect() {
    final hidden = _hidden();
    final all = _snapshot();
    final map = <String, Object?>{};
    for (final item in widget.items) {
      if (!hidden.contains(item.key)) map[item.key] = all.raw(item.key);
    }
    return SheetFormValues(map);
  }

  void _setValue(String key, Object? value) {
    if (!mounted) return;
    setState(() => _values[key] = value);
  }

  // ── 提交 ──────────────────────────────────────────────────────
  Future<void> _submit() async {
    if (_busy) return;
    final form = _formKey.currentState;
    if (form != null && !form.validate()) return;

    final values = _collect();
    final handler = widget.onSubmit;

    if (handler == null) {
      if (mounted) SheetActions.close(context, values);
      return;
    }

    setState(() => _saving = true);
    try {
      await handler(values);
      if (mounted) SheetActions.close(context, values);
    } catch (e) {
      if (mounted) {
        AppFeedback.of(context).error('保存失败：${AppErrorText.of(e)}');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── 渲染分发 ──────────────────────────────────────────────────
  Widget _buildItem(SheetFormItem item) {
    return switch (item) {
      SheetFormSingleLineTextItem() => SheetSingleLineFormField(
          label: item.label ?? '',
          controller: _controllers[item.key]!,
          isRequired: item.isRequired,
          hintText: item.hint,
          maxLength: item.maxLength,
          showClearButton: item.showClearButton,
          keyboardType: item.keyboardType,
          textInputAction: item.textInputAction,
          validator: item.validator == null
              ? null
              : (v) => item.validator!(v ?? ''),
          onChanged: item.onChanged,
        ),
      SheetFormMultiLineTextItem() => SheetMultiLineFormField(
          label: item.label ?? '',
          controller: _controllers[item.key]!,
          isRequired: item.isRequired,
          hintText: item.hint,
          maxLength: item.maxLength,
          maxLines: item.maxLines,
          minLines: item.minLines,
          showClearButton: item.showClearButton,
          showCounter: item.showCounter,
          keyboardType: item.keyboardType,
          textInputAction: item.textInputAction,
          validator: item.validator == null
              ? null
              : (v) => item.validator!(v ?? ''),
          onChanged: item.onChanged,
        ),
      SheetFormAvatarItem() => SheetAvatarField(
          size: AppSheetSize.avatarSize,
          onTap: item.onTap,
          image: item.builder(
            context,
            (v) => _setValue(item.key, v),
            AppSheetSize.avatarSize,
          ),
        ),
      SheetFormTagsItem() => SheetFormLabeledRow(
          label: item.label,
          isRequired: item.isRequired,
          child: SheetTagGroup<Object>(
            tags: item.options,
            selected: (_values[item.key] is Set<Object>)
                ? _values[item.key] as Set<Object>
                : const <Object>{},
            onToggle: (Object value) {
              final next = Set<Object>.of(
                (_values[item.key] is Set<Object>)
                    ? _values[item.key] as Set<Object>
                    : const <Object>{},
              );
              if (!next.remove(value)) next.add(value);
              _setValue(item.key, next);
            },
          ),
        ),
      SheetFormToggleItem() => _buildToggle(item),
      SheetFormCustomItem() => SheetFormLabeledRow(
          label: item.label,
          isRequired: item.isRequired,
          child: item.builder(context, (v) => _setValue(item.key, v)),
        ),
      SheetFormNoteItem() => SheetCaption(
          text: item.text,
          centered: item.centered,
          align: item.centered ? TextAlign.center : item.align,
        ),
    };
  }

  Widget _buildToggle(SheetFormToggleItem item) {
    final bool value = (_values[item.key] is bool)
        ? _values[item.key] as bool
        : item.initialValue;
    void onChanged(bool v) {
      _setValue(item.key, v);
      item.onChanged?.call(v);
    }

    final String? info = item.infoMessage;
    if (info == null) {
      return SheetSwitchRow(
        label: item.label ?? '',
        value: value,
        onChanged: onChanged,
        isRequired: item.isRequired,
      );
    }
    return SizedBox(
      height: AppSheetSize.formRowHeight,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: SheetFormLabel(
                    label: item.label ?? '',
                    style: SheetText.of(context).formLabel,
                    isRequired: item.isRequired,
                  ),
                ),
                AppInfoTip(message: info),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final hidden = _hidden();
    final List<SheetFormDynamicRow> rows = widget.dynamicRows;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < widget.items.length; i++)
            if (!hidden.contains(widget.items[i].key)) ...<Widget>[
              if (i > 0)
                SizedBox(
                  height: (widget.items[i] is SheetFormAvatarItem ||
                          widget.items[i - 1] is SheetFormAvatarItem)
                      ? AppSheetSize.sectionGap
                      : AppSheetSize.itemGap,
                ),
              if (widget.items[i].dividerAbove) ...<Widget>[
                AppDivider(
                  height: 1,
                  thickness: AppBorderSpec.hairline,
                  color: p.dividerColor,
                ),
                const SizedBox(height: AppSheetSize.itemGap),
              ],
              _buildItem(widget.items[i]),
              // 说明行挂在「非隐藏项」块内：条件显隐关掉 penaltyAmount 时，
              // 挂在它后面的违约金参考值行自然一并消失，不会留一条孤儿提示。
              for (final SheetFormDynamicRow row in rows)
                if (row.afterKey == widget.items[i].key) ...<Widget>[
                  const SizedBox(height: AppSheetSize.itemGap),
                  row.builder(_collect()),
                ],
            ],
          if (widget.submit) ...<Widget>[
            const SizedBox(height: AppSheetSize.sectionGap),
            SheetGradientButton(
              label: widget.submitLabel,
              onPressed: () => unawaited(_submit()),
              loading: _busy,
            ),
          ],
        ],
      ),
    );
  }
}
