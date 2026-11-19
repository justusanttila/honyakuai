import 'package:flutter/material.dart';

/// Small tonal buttons for selecting chapters: Select all / Deselect all,
/// and Select from chapter…, side by side.
class SelectionActionsBar extends StatelessWidget {
  final bool selectAll;
  final VoidCallback onToggleSelectAll;

  /// Selects the untranslated chapters from a chapter the user names on.
  final VoidCallback? onSelectFrom;

  /// More buttons after these (Load new chapters).
  final List<Widget> extra;

  const SelectionActionsBar({
    this.extra = const [],
    super.key,
    required this.selectAll,
    required this.onToggleSelectAll,
    this.onSelectFrom,
  });

  static ButtonStyle get buttonStyle => FilledButton.styleFrom(
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    minimumSize: const Size(0, 34),
  );

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          style: buttonStyle,
          icon: Icon(selectAll ? Icons.deselect : Icons.select_all, size: 18),
          label: Text(selectAll ? 'Deselect all' : 'Select all'),
          onPressed: onToggleSelectAll,
        ),
        if (onSelectFrom != null)
          FilledButton.tonalIcon(
            key: const Key('select-from'),
            style: buttonStyle,
            icon: const Icon(Icons.skip_next, size: 18),
            label: const Text('From chapter…'),
            onPressed: onSelectFrom,
          ),
        ...extra,
      ],
    );
  }
}
