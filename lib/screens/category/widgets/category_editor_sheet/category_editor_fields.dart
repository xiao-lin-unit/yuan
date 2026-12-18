part of '../category_editor_sheet.dart';
class _IconField extends StatefulWidget {
  const _IconField({required this.initial, required this.onChanged});

  final CategoryIcon initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_IconField> createState() => _IconFieldState();
}

class _IconFieldState extends State<_IconField> {
  late String _iconKey;
  ImageRef? _imageRef;
  ImageCandidate? _candidate;
  late bool _imageMode;

  @override
  void initState() {
    super.initState();
    _iconKey = widget.initial.kind == CategoryIconKind.icon
        ? widget.initial.value
        : 'other';
    _imageRef = widget.initial.imageRef;
    _imageMode = widget.initial.kind == CategoryIconKind.image;
  }

  CategoryIconInput _input() => _imageMode
      ? CategoryIconInput(
          kind: CategoryIconKind.image,
          imageRef: _candidate == null ? _imageRef : null,
          candidate: _candidate,
        )
      : CategoryIconInput(
          kind: CategoryIconKind.icon,
          iconKey: _iconKey,
        );

  void _emit() => widget.onChanged(_input());

  void _pickBuiltIn(String key) {
    setState(() {
      _iconKey = key;
      _imageMode = false;
      _candidate = null;
      _imageRef = null;
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final p = SheetPalette.of(context);
    final cs = AppColorSpec.global(context);
    final AppComponentColors colors = AppColorSpec.component(context);
    final AppSpecialColors special = AppColorSpec.special(context);
    final SheetText text = SheetText.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(_kIconLabel, style: text.sectionLabel),
        const SizedBox(height: AppSpacingSpec.gapSm),
        Row(
          children: <Widget>[
            _imageMode
                ? SingleImagePickerWidget(
                    initialRef: _imageRef,
                    category: ImageCategory.categoryIcon,
                    size: _kIconPreviewSize,
                    shape: ImageShape.circle,
                    placeholder: _BuiltInPreview(iconKey: _iconKey),
                    onImageChanged: (Object? value) {
                      setState(() {
                        if (value is ImageCandidate) {
                          _candidate = value;
                        } else {
                          // ❌ 清空 → 回到内置图标模式
                          _candidate = null;
                          _imageRef = null;
                          _imageMode = false;
                        }
                      });
                      _emit();
                    },
                  )
                : GestureDetector(
                    onTap: () {
                      setState(() => _imageMode = true);
                      _emit();
                    },
                    child: _BuiltInPreview(iconKey: _iconKey),
                  ),
            const SizedBox(width: AppSpacingSpec.gapSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _MiniButton(
                    label: _imageMode ? '恢复默认图标' : '上传图片',
                    emphasized: !_imageMode,
                    onTap: () {
                      setState(() {
                        if (_imageMode) {
                          _imageMode = false;
                          _candidate = null;
                          _imageRef = null;
                        } else {
                          _imageMode = true;
                        }
                      });
                      _emit();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacingSpec.gapSm),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _kIconColumns,
            mainAxisSpacing: AppSpacingSpec.gapXxs,
            crossAxisSpacing: AppSpacingSpec.gapXxs,
          ),
          itemCount: AppIcons.categoryIconKeys.length,
          itemBuilder: (BuildContext context, int i) {
            final String key = AppIcons.categoryIconKeys[i];
            final bool selected = !_imageMode && key == _iconKey;
            return GestureDetector(
              onTap: () => _pickBuiltIn(key),
              child: Container(
                height: _kIconCellSize,
                decoration: BoxDecoration(
                  color: selected
                      ? p.selectedTint
                      : colors.badge,
                  borderRadius: BorderRadius.circular(AppRadiusSpec.small),
                  border: selected
                      ? AppBorderSpec.outlineOf(
                          cs,
                          color: special.selectedIcon,
                          width: AppBorderSpec.emphasis,
                        )
                      : null,
                ),
                alignment: Alignment.center,
                child: Icon(
                  AppIcons.categoryIcon(key),
                  size: AppIconSize.medium,
                  color: selected
                      ? special.selectedIcon
                      : colors.onChipIdle,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BuiltInPreview extends StatelessWidget {
  const _BuiltInPreview({required this.iconKey});

  final String iconKey;

  @override
  Widget build(BuildContext context) => AppIconBadge(
        icon: AppIcons.categoryIcon(iconKey),
        size: _kIconPreviewSize,
        iconSize: AppIconSize.medium,
        tone: null,
        index: 0,
      );
}

/// 排序输入：只允许 1~max 的数字，换成 0-based 下标上抛。
class _OrderField extends StatefulWidget {
  const _OrderField({
    required this.initial,
    required this.max,
    required this.onChanged,
  });

  final int initial;
  final int max;
  final ValueChanged<Object?> onChanged;

  @override
  State<_OrderField> createState() => _OrderFieldState();
}

class _OrderFieldState extends State<_OrderField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initial}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String raw) {
    final int parsed = int.tryParse(raw) ?? 1;
    final int clamped = parsed.clamp(1, widget.max < 1 ? 1 : widget.max).toInt();
    // 0-based 目标下标直接交给 Controller.save(targetIndex)。
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            decoration: AppDecorations.field(context),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacingSpec.gapSm),
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              onChanged: _onChanged,
              style: SheetText.of(context).fieldValue,
              decoration: const InputDecoration(
                // 底色由外层 AppDecorations.field 统一给；关掉主题填充，
                // 否则会在这层亮底里再套一层 t.field 灰底。
                filled: false,
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: EdgeInsets.symmetric(vertical: AppSpacingSpec.gapSm),
              ),
            ),
          ),
        ],
      );
}

/// 语义标记：单选三段（不打标记 / A / B）。
class _ChoiceField extends StatefulWidget {
  const _ChoiceField({
    required this.options,
    required this.initial,
    required this.onChanged,
  });

  final List<AppSegmentOption<String>> options;
  final String initial;
  final ValueChanged<Object?> onChanged;

  @override
  State<_ChoiceField> createState() => _ChoiceFieldState();
}

class _ChoiceFieldState extends State<_ChoiceField> {
  late String _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              for (final AppSegmentOption<String> o in widget.options)
                ButtonSegment<String>(value: o.value, label: Text(o.label)),
            ],
            selected: <String>{_value},
            showSelectedIcon: false,
            onSelectionChanged: (Set<String> next) {
              if (next.isEmpty) return;
              setState(() => _value = next.first);
              widget.onChanged(_value);
            },
          ),
        ],
      );
}

/// 编辑器里的小按钮（上传图片 / 恢复默认）。
class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.label,
    required this.onTap,
    this.emphasized = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final cs = AppColorSpec.global(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: kMinTapTarget - AppSpacingSpec.gapSm,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: emphasized ? cs.primaryContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadiusSpec.small + 2),
        ),
        child: Text(
          label,
          style: SheetText.of(context).chipLabel.copyWith(
                color: emphasized ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}

/// 编辑对象没动图标时的兜底值（用户不改图标 → FormSheetValues 里是 null）。
CategoryIconInput _initialIconFor(CategoryRecord? category) {
  final CategoryIcon icon = category?.icon ??
      const CategoryIcon(kind: CategoryIconKind.icon, value: 'other');
  return switch (icon.kind) {
    CategoryIconKind.icon => CategoryIconInput(
        kind: CategoryIconKind.icon,
        iconKey: icon.value,
      ),
    CategoryIconKind.image => CategoryIconInput(
        kind: CategoryIconKind.image,
        imageRef: icon.imageRef,
      ),
    CategoryIconKind.text => CategoryIconInput(
        kind: CategoryIconKind.text,
      ),
  };
}
