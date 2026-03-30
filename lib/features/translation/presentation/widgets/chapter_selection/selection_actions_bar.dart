import 'package:flutter/material.dart';

class SelectionActionsBar extends StatelessWidget {
  final Widget? resetAllAction;
  final bool selectAll;
  final VoidCallback onToggleSelectAll;

  const SelectionActionsBar({
    super.key,
    this.resetAllAction,
    required this.selectAll,
    required this.onToggleSelectAll,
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
      ],
    );
  }
}
