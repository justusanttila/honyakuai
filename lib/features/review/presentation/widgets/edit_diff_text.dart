import 'package:material_ui/material_ui.dart';

import '../../domain/word_diff.dart';

/// Old and new text of one paragraph in an edit proposal.
///
/// Shows only the changed words, struck through in red and added in green,
/// inside the paragraph. When most of the paragraph changed, falls back to
/// the old text struck through above the new text.
class EditDiffText extends StatelessWidget {
  const EditDiffText({super.key, required this.before, required this.after});

  final String before;
  final String after;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodySmall;
    final removedBg = theme.colorScheme.error.withValues(alpha: 0.16);
    final addedBg = Colors.green.withValues(alpha: 0.22);
    final removedStyle = base?.copyWith(
      backgroundColor: removedBg,
      decoration: TextDecoration.lineThrough,
      decorationColor: theme.colorScheme.error,
    );
    final addedStyle = base?.copyWith(backgroundColor: addedBg);

    final parts = before.isEmpty || after.isEmpty
        ? null
        : wordDiff(before, after);

    if (parts == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (before.isNotEmpty)
            Container(
              color: theme.colorScheme.error.withValues(alpha: 0.10),
              padding: const EdgeInsets.all(4),
              child: Text(
                before,
                style: base?.copyWith(decoration: TextDecoration.lineThrough),
              ),
            ),
          Container(
            color: Colors.green.withValues(alpha: 0.14),
            padding: const EdgeInsets.all(4),
            child: Text(after, style: base),
          ),
        ],
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.all(4),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            for (final p in parts)
              TextSpan(
                text: p.text,
                style: switch (p.op) {
                  DiffOp.same => null,
                  DiffOp.removed => removedStyle,
                  DiffOp.added => addedStyle,
                },
              ),
          ],
        ),
      ),
    );
  }
}
