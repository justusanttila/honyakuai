import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Whether [label] holds every word of [query], ignoring case, so that
/// "llama 70b" finds "meta-llama/llama-3.3-70b-instruct".
bool menuEntryMatches(String label, String query) {
  final text = label.toLowerCase();
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .every(text.contains);
}

/// The look of the entry in use in a menu: a tint of the accent behind the
/// whole row, so it stands out from the entries around it. Null for the
/// others, which keep the menu's own look.
ButtonStyle? menuEntryStyle(BuildContext context, {required bool selected}) =>
    selected
    ? MenuItemButton.styleFrom(
        backgroundColor: Theme.of(
          context,
        ).colorScheme.primary.withValues(alpha: 0.16),
      )
    : null;

/// A search box at the top of a long menu; what is typed narrows the
/// entries below it, and Enter takes the first one left.
///
/// On desktop it takes the focus when the menu opens, so typing starts the
/// search. On a phone it waits for a tap, because the keyboard would
/// otherwise cover half the list before the user wanted it.
class MenuSearchField extends StatelessWidget {
  const MenuSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmitted;

  static bool get _desktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      // The menu takes the arrow keys to move between entries; left and
      // right move the cursor in the box instead.
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(
            LogicalKeyboardKey.arrowLeft,
          ): ExtendSelectionByCharacterIntent(
            forward: false,
            collapseSelection: true,
          ),
          SingleActivator(
            LogicalKeyboardKey.arrowRight,
          ): ExtendSelectionByCharacterIntent(
            forward: true,
            collapseSelection: true,
          ),
        },
        child: TextField(
          key: const Key('menu-search'),
          controller: controller,
          autofocus: _desktop,
          onChanged: onChanged,
          onSubmitted: (_) => onSubmitted?.call(),
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            border: const OutlineInputBorder(),
          ),
        ),
      ),
    );
  }
}
