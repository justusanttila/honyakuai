import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../providers/translation_state_provider.dart';
import '../../../../../core/presentation/app_snack_bar.dart';

class ChapterSelectionResetDialogs {
  static void showResetChapterDialog(
    BuildContext context,
    WidgetRef ref,
    String bookId,
    String chapterTitle,
    int chapterIndex, {
    Iterable<int> batchIds = const [],
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Translation'),
        content: Text(
          'Are you sure you want to reset the translation for "$chapterTitle"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              try {
                await ref
                    .read(translationStateProvider.notifier)
                    .resetChapterTranslation(bookId, chapterIndex);
                ref
                    .read(translationStateProvider.notifier)
                    .clearFailedBatches(bookId, batchIds);
                if (context.mounted) {
                  Snacks.of(
                    context,
                  ).success('Reset translation for "$chapterTitle"');
                }
              } catch (e) {
                if (context.mounted) {
                  Snacks.of(context).error('Failed to reset: $e');
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  static void showResetMetadataDialog(
    BuildContext context,
    WidgetRef ref,
    String bookId,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Metadata Translation'),
        content: const Text(
          'Delete the translated title, author, synopsis, tags and chapter '
          'titles of this book? The chapters\' translated text stays. This '
          'cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              try {
                await ref
                    .read(translationStateProvider.notifier)
                    .resetMetadataTranslation(bookId);
                if (context.mounted) {
                  Snacks.of(context).success('Reset metadata translation');
                }
              } catch (e) {
                if (context.mounted) {
                  Snacks.of(context).error('Failed to reset metadata: $e');
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  static void showResetAllDialog(
    BuildContext context,
    WidgetRef ref,
    String bookId,
    int translatedCount,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset All Translations'),
        content: Text(
          'Are you sure you want to reset all $translatedCount translated batches? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              try {
                await ref
                    .read(translationStateProvider.notifier)
                    .resetAllTranslations(bookId);
                if (context.mounted) {
                  Snacks.of(context).success('Reset all translations');
                }
              } catch (e) {
                if (context.mounted) {
                  Snacks.of(context).error('Failed to reset: $e');
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );
  }

  static void showResetBatchDialog(
    BuildContext context,
    WidgetRef ref,
    String bookId,
    String batchLabel,
    List<int> chapterIndices,
    Set<int> translatedSet, {
    Iterable<int> batchIds = const [],
  }) {
    final translatedInBatch = chapterIndices
        .where(translatedSet.contains)
        .toList();
    if (translatedInBatch.isEmpty) {
      // A failed batch with nothing translated has nothing to reset: take
      // the failed mark off so it can be translated again.
      ref
          .read(translationStateProvider.notifier)
          .clearFailedBatches(bookId, batchIds);
      Snacks.of(context).success('"$batchLabel" is ready to translate again');
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Batch Translations'),
        content: Text(
          'Are you sure you want to reset ${translatedInBatch.length} translated chapters in "$batchLabel"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(context).pop();
              try {
                await ref
                    .read(translationStateProvider.notifier)
                    .resetChaptersTranslation(bookId, translatedInBatch);
                ref
                    .read(translationStateProvider.notifier)
                    .clearFailedBatches(bookId, batchIds);
                if (context.mounted) {
                  Snacks.of(
                    context,
                  ).success('Reset ${translatedInBatch.length} translations');
                }
              } catch (e) {
                if (context.mounted) {
                  Snacks.of(context).error('Failed to reset: $e');
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }
}
