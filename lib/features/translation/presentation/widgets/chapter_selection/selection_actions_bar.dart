import 'package:flutter/material.dart';

class SelectionActionsBar extends StatelessWidget {
  final Widget? resetAllAction;
  final bool selectAll;
  final VoidCallback onToggleSelectAll;

  /// Selects the untranslated chapters from a chapter the user names on.
  final VoidCallback? onSelectFrom;

  const SelectionActionsBar({
    super.key,
    this.resetAllAction,
    required this.selectAll,
    required this.onToggleSelectAll,
    this.onSelectFrom,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (resetAllAction != null) resetAllAction!,
        TextButton.icon(
          icon: Icon(selectAll ? Icons.deselect : Icons.select_all),
          label: Text(selectAll ? 'Deselect All' : 'Select All'),
          onPressed: onToggleSelectAll,
        ),
        if (onSelectFrom != null)
          TextButton.icon(
            key: const Key('select-from'),
            icon: const Icon(Icons.skip_next),
            label: const Text('Select from chapter…'),
            onPressed: onSelectFrom,
          ),
      ],
    );
  }
}
