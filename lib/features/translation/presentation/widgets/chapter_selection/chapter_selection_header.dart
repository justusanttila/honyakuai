import 'package:flutter/material.dart';

/// "Chapters" with an optional ⋮ menu beside it, then the selection
/// buttons.
class ChapterSelectionHeader extends StatelessWidget {
  final Widget actions;

  /// Shown at the end of the title row (the ⋮ menu).
  final Widget? menu;

  const ChapterSelectionHeader({super.key, required this.actions, this.menu});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Chapters',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (menu != null) menu!,
            ],
          ),
        ),
        const SizedBox(height: 4),
        actions,
      ],
    );
  }
}
