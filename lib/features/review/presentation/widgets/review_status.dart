import 'package:material_ui/material_ui.dart';

import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';

/// Colour and wording for a batch's review status.
({Color color, String label, IconData icon}) reviewStatusStyle(
  BuildContext context,
  ReviewBatch batch,
) {
  final scheme = Theme.of(context).colorScheme;
  if (!batch.row.isTranslated && !batch.hasText) {
    return (
      color: scheme.outline,
      label: 'Not translated',
      icon: Icons.radio_button_unchecked,
    );
  }
  return switch (batch.status) {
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
    ReviewStatus.legacy => (
      color: Colors.blueGrey,
      label: 'Old format',
      icon: Icons.history,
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
  const StatusPill({super.key, required this.batch});
  final ReviewBatch batch;

  @override
  Widget build(BuildContext context) {
    final style = reviewStatusStyle(context, batch);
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
          Text(
            style.label,
            style: TextStyle(fontSize: 12, color: style.color),
          ),
        ],
      ),
    );
  }
}
