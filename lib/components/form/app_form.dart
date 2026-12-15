import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:yuan/components/atoms/app_button.dart';
import 'package:yuan/components/crosscutting/app_l10n.dart';
import 'package:yuan/components/tokens/app_tokens.dart';
import 'package:yuan/components/form/field_config.dart';
import 'package:yuan/components/form/form_controller.dart';
import 'package:yuan/components/form/form_item.dart';
import 'package:yuan/styles/spec/app_spec.dart';

/// 【所属模块】components/form · 配置驱动表单容器（核心目标）
/// 【实现功能】使用侧只传「内容」：`AppForm(fields: [...], onSubmit: ...)`；字段自己描述、自己渲染、自己校验，容器按 sections / layout 排布并统一提交锁与焦点链。
/// 【使用限制】`fields` 的 key 必须唯一且与后端字段名对齐；`sections` 的 keys 必须都在 fields 中（debug 断言）；外部持有的 controller 走 `.value` 构造不接管生命周期；容器里禁止 `switch (field.type)`。
/// 【入参与结果】`AppForm({required fields, required onSubmit, controller, sections, layout, slots, submitLabel, showSubmit})`；`onSubmit` 为 `Future<void>` Function(Map, FormController)，校验通过后才调用；`slots` 按 key 覆盖渲染。
/// 【异常与调用方处理】`onSubmit` 内部异常原样上抛但提交锁一定在 finally 中解除，调用方需自行 try/catch 并用 `setErrors` 回填后端错误；await 后使用 context 必须自行检查 mounted。
enum FormLayout { singleColumn, twoColumn, compact }

@immutable
class FormSection {
  const FormSection(this.title, this.keys, {this.helper});
  final String title;
  final List<String> keys;
  final String? helper;
}

class AppForm extends StatefulWidget {
  const AppForm({
    super.key,
    required this.fields,
    required this.onSubmit,
    this.controller,
    this.sections,
    this.layout = FormLayout.singleColumn,
    this.slots = const {},
    this.submitLabel,
    this.showSubmit = true,
  });
  final List<FieldConfig> fields;
  final Future<void> Function(Map<String, dynamic>, FormController) onSubmit;
  final FormController? controller;
  final List<FormSection>? sections;
  final FormLayout layout;
  final Map<String, Widget Function(FieldContext)> slots;
  final String? submitLabel;
  final bool showSubmit;

  @override
  State<AppForm> createState() => _AppFormState();
}

class _AppFormState extends State<AppForm> {
  final List<FocusNode> _nodes = <FocusNode>[];
  FormController? _owned;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _owned = FormController(fields: widget.fields);
    }
    for (var i = 0; i < widget.fields.length; i++) {
      _nodes.add(FocusNode());
    }
    assert(() {
      final keys = widget.fields.map((f) => f.key).toSet();
      if (keys.length != widget.fields.length) {
        throw FlutterError('AppForm: duplicate field key');
      }
      for (final s in widget.sections ?? const <FormSection>[]) {
        for (final k in s.keys) {
          assert(keys.contains(k), 'AppForm: unknown section key=$k');
        }
      }
      return true;
    }());
  }

  FormController get _controller => widget.controller ?? _owned!;

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    _owned?.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final c = _controller;
    if (!c.validate()) return;
    c.setSubmitting(true);
    try {
      await widget.onSubmit(c.values, c);
    } finally {
      c.setSubmitting(false);
    }
  }

  Widget _wrap(Widget child, int index) {
    if (widget.layout == FormLayout.twoColumn) {
      return SizedBox(
        width: widget.fields[index].span >= 2 ? double.infinity : null,
        child: child,
      );
    }
    return child;
  }

  @override
  Widget build(BuildContext context) {
    final content = ChangeNotifierProvider<FormController>.value(
      value: _controller,
      child: _FormBody(
        form: widget,
        nodes: _nodes,
        controller: _controller,
        wrap: _wrap,
        onSubmit: _submit,
      ),
    );
    return content;
  }
}

class _FormBody extends StatelessWidget {
  const _FormBody({
    required this.form,
    required this.nodes,
    required this.controller,
    required this.wrap,
    required this.onSubmit,
  });
  final AppForm form;
  final List<FocusNode> nodes;
  final FormController controller;
  final Widget Function(Widget, int) wrap;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final fields = form.fields;
    final gap = form.layout == FormLayout.compact
        ? AppSpacingSpec.formFieldGapV
        : AppSpacingSpec.formItemGapV;
    final tiles = <Widget>[];
    for (var i = 0; i < fields.length; i++) {
      tiles.add(wrap(
        _FieldSlot(
          config: fields[i],
          controller: controller,
          form: form,
          focusNode: nodes[i],
          nextFocus: i + 1 < nodes.length
              ? () => nodes[i + 1].requestFocus()
              : () => nodes[i].unfocus(),
          index: i,
        ),
        i,
      ));
    }

    Widget list;
    if (form.layout == FormLayout.twoColumn) {
      list = Wrap(
        spacing: AppSpacingSpec.formFieldGapH,
        runSpacing: AppSpacingSpec.formFieldGapV,
        children: tiles,
      );
    } else {
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            tiles[i],
          ],
        ],
      );
    }

    final sections = form.sections;
    if (sections != null && sections.isNotEmpty) {
      final grouped = <Widget>[];
      for (final s in sections) {
        if (s.title.isNotEmpty) {
          grouped.add(Padding(
            padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
            child: Text(s.title, style: Theme.of(context).textTheme.titleSmall),
          ));
        }
        if (s.helper != null) {
          grouped.add(Padding(
            padding: const EdgeInsets.only(bottom: AppSpacingSpec.gapXs),
            child: Text(s.helper!, style: Theme.of(context).textTheme.bodySmall),
          ));
        }
        final indices = <int>[
          for (var i = 0; i < fields.length; i++)
            if (s.keys.contains(fields[i].key)) i,
        ];
        for (var j = 0; j < indices.length; j++) {
          if (j > 0) grouped.add(SizedBox(height: gap));
          grouped.add(tiles[indices[j]]);
        }
        grouped.add(const SizedBox(height: AppSpacingSpec.formGroupGap));
      }
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: grouped,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        list,
        if (form.showSubmit) ...[
          SizedBox(height: AppSpacingSpec.formGroupGap),
          Selector<FormController, bool>(
            selector: (_, c) => c.submitting,
            builder: (context, busy, _) => AppButton(
              form.submitLabel ?? AppL10n.submit,
              busy: busy,
              onPressed: onSubmit,
            ),
          ),
        ],
      ],
    );
  }
}

class _FieldSlot extends StatelessWidget {
  const _FieldSlot({
    required this.config,
    required this.controller,
    required this.form,
    required this.focusNode,
    required this.nextFocus,
    required this.index,
  });
  final FieldConfig config;
  final FormController controller;
  final AppForm form;
  final FocusNode focusNode;
  final VoidCallback nextFocus;
  final int index;

  @override
  Widget build(BuildContext context) => Selector<FormController, FieldSnapshot>(
        selector: (_, c) => c.snapshotFor(config.key),
        builder: (context, snap, _) {
          if (!snap.visible) return const SizedBox.shrink();
          final ctx = FieldContext(
            value: snap.value,
            errorText: snap.error,
            enabled: snap.enabled,
            onChanged: (v) => controller.patch(config.key, v),
            tokens: AppTokens.of(context),
            allValues: controller.values,
            focusNode: focusNode,
            nextFocus: nextFocus,
          );
          final control = form.slots[config.key]?.call(ctx) ?? config.build(ctx);
          if (config.hasOwnLabel) return control;
          return FormItem(
            label: config.label,
            required: config.required,
            errorText: snap.error,
            helper: config.helper,
            child: control,
          );
        },
      );
}
