import 'package:material_ui/material_ui.dart';

import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';

/// Colour and wording for a chapter's review status.
({Color color, String label, IconData icon}) reviewStatusStyle(
  BuildContext context,
  ReviewChapter chapter,
) {
  final scheme = Theme.of(context).colorScheme;
  if (!chapter.hasText && chapter.issues.isEmpty) {
    return (
      color: scheme.outline,
      label: 'Not translated',
      icon: Icons.radio_button_unchecked,
    );
  }
  if (!chapter.isTranslated && chapter.status != ReviewStatus.failed) {
    return (
      color: Colors.blueGrey,
      label:
          '${chapter.translatedCount} of ${chapter.paragraphCount} paragraphs '
          'translated',
      icon: Icons.incomplete_circle,
    );
  }
  return switch (chapter.status) {
    ReviewStatus.clean => (
      color: Colors.green.shade600,
      label: 'Clean',
      icon: Icons.check_circle,
    ),
    ReviewStatus.needsReview => (
      color: Colors.amber.shade700,
      label: 'Needs review',
      icon: Icons.error_outline,
    ),
    ReviewStatus.failed => (
      color: scheme.error,
      label: 'Failed checks',
      icon: Icons.cancel,
    ),
    _ => (color: scheme.outline, label: 'Pending', icon: Icons.schedule),
  };
}

Color issueColor(BuildContext context, IssueSeverity severity) =>
    switch (severity) {
      IssueSeverity.error => Theme.of(context).colorScheme.error,
      IssueSeverity.warning => Colors.amber.shade700,
      IssueSeverity.info => Theme.of(context).colorScheme.primary,
    };

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.chapter});
  final ReviewChapter chapter;

  @override
  Widget build(BuildContext context) {
    final style = reviewStatusStyle(context, chapter);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.color),
          const SizedBox(width: 4),
          Text(style.label, style: TextStyle(fontSize: 12, color: style.color)),
        ],
      ),
    );
  }
}
