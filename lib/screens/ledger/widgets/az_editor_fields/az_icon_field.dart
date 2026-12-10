part of '../az_editor_fields.dart';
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
