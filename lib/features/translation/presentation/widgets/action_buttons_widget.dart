import 'package:flutter/material.dart';
import '../../../../core/utils/book_id.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../core/utils/platform_files.dart';
import '../../../../core/providers/project_provider.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state.dart';
import '../providers/chapter_status_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/translation_providers.dart';

class ActionButtonsWidget extends HookConsumerWidget {
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;

  /// On a phone the buttons sit in a bar pinned under the chapter list:
  /// Start takes the width and Export EPUB shrinks to an icon.
  final bool compact;

  const ActionButtonsWidget({
    super.key,
    required this.selectedChapters,
    required this.selectedMetadata,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translationState = ref.watch(translationStateProvider);
    final apiKey = ref.watch(apiKeyProvider);
    final aiProvider = ref.watch(aiProviderProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final epubPath = ref.watch(epubPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);

    final bookId = ref.watch(currentBookIdProvider);

    // Another book's run leaves this one free to queue chapters behind it.
    final run = ref.watch(activeRunProvider);
    final runningElsewhere = run != null && run.bookId != bookId;

    // Check if any translated chapters exist
    final hasTranslatedChapters = bookId != null
        ? ref
              .watch(hasTranslatedChaptersProvider(bookId))
              .maybeWhen(
                data: (hasChapters) => hasChapters,
                orElse: () => false,
              )
        : false;

    final requiresApiKey =
        aiProvider != AIProviderType.kobolcpp &&
        aiProvider != AIProviderType.fakeai;
    final hasModels = availableModels.maybeWhen(
      data: (models) => models.isNotEmpty,
      orElse: () => false,
    );
    final canStart =
        epubPath != null &&
        epubPathValid &&
        (selectedChapters.value.isNotEmpty || selectedMetadata.value) &&
        (!requiresApiKey || (apiKey != null && apiKey.isNotEmpty)) &&
        hasModels;
    final isTranslatingNow =
        !runningElsewhere &&
        translationState.maybeWhen(
          translating: (_, _, _, _, _) => true,
          orElse: () => false,
        );
    final isBusy = translationState.maybeWhen(
      loading: (_) => true,
      translating: (_, _, _, _, _) => true,
      orElse: () => false,
    );
    final canExportEpub =
        epubPath != null && epubPathValid && hasTranslatedChapters;

    final validation =
        !canStart &&
            translationState.maybeWhen(idle: () => true, orElse: () => false)
        ? Text(
            _getValidationMessage(ref),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
            textAlign: TextAlign.center,
          )
        : null;

    if (compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (validation != null) ...[validation, const SizedBox(height: 6)],
          Row(
            children: [
              Expanded(
                child: _primaryButton(
                  context,
                  ref,
                  padding: 14,
                  isTranslatingNow: isTranslatingNow,
                  runningElsewhere: runningElsewhere,
                  canStart: canStart,
                  isBusy: isBusy,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.file_download),
                tooltip: 'Export EPUB',
                onPressed: canExportEpub
                    ? () => _exportEpub(context, ref)
                    : null,
              ),
            ],
          ),
        ],
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final startButton = _primaryButton(
                  context,
                  ref,
                  padding: 16,
                  isTranslatingNow: isTranslatingNow,
                  runningElsewhere: runningElsewhere,
                  canStart: canStart,
                  isBusy: isBusy,
                );

                final exportEpubButton = FilledButton.tonalIcon(
                  icon: const Icon(Icons.file_download),
                  label: const Text('Export EPUB'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(16),
                  ),
                  onPressed: canExportEpub
                      ? () => _exportEpub(context, ref)
                      : null,
                );

                // Wide: one row, with Start emphasized.
                if (constraints.maxWidth >= 640) {
                  return Row(
                    children: [
                      Expanded(flex: 2, child: startButton),
                      const SizedBox(width: 8),
                      Expanded(child: exportEpubButton),
                    ],
                  );
                }

                // Otherwise Export EPUB sits under Start.
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    startButton,
                    const SizedBox(height: 8),
                    exportEpubButton,
                  ],
                );
              },
            ),
            if (validation != null) ...[const SizedBox(height: 8), validation],
          ],
        ),
      ),
    );
  }

  /// Start, Stop, or (while another book is being translated) Add to queue.
  Widget _primaryButton(
    BuildContext context,
    WidgetRef ref, {
    required double padding,
    required bool isTranslatingNow,
    required bool runningElsewhere,
    required bool canStart,
    required bool isBusy,
  }) {
    if (runningElsewhere) {
      return FilledButton.icon(
        icon: const Icon(Icons.playlist_add),
        label: const Text('Add to queue'),
        style: FilledButton.styleFrom(padding: EdgeInsets.all(padding)),
        onPressed: canStart ? () => _addToQueue(context, ref) : null,
      );
    }
    final stop = _startStopButton(
      context,
      ref,
      padding: padding,
      isTranslatingNow: isTranslatingNow,
      canStart: canStart,
      isBusy: isBusy,
      short: isTranslatingNow && canStart,
    );
    // This book runs: chapters chosen now wait in the queue behind the run.
    if (isTranslatingNow && canStart) {
      return Row(
        children: [
          Expanded(child: stop),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              key: const Key('queue-selection-while-running'),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Add to queue'),
              style: FilledButton.styleFrom(padding: EdgeInsets.all(padding)),
              onPressed: () => _addToQueue(context, ref),
            ),
          ),
        ],
      );
    }
    return stop;
  }

  Widget _startStopButton(
    BuildContext context,
    WidgetRef ref, {
    required double padding,
    required bool isTranslatingNow,
    required bool canStart,
    required bool isBusy,
    bool short = false,
  }) {
    return FilledButton.icon(
      icon: Icon(isTranslatingNow ? Icons.stop : Icons.play_arrow),
      label: Text(
        isTranslatingNow
            ? (short ? 'Stop' : 'Stop translation')
            : 'Start translation',
      ),
      style: FilledButton.styleFrom(
        padding: EdgeInsets.all(padding),
        backgroundColor: isTranslatingNow
            ? Theme.of(context).colorScheme.error
            : null,
      ),
      onPressed: isTranslatingNow
          ? () =>
                ref.read(translationStateProvider.notifier).cancelTranslation()
          : ((!isBusy && canStart) ? () => _startTranslation(ref) : null),
    );
  }

  /// Queues the chosen chapters to run after the current translation.
  Future<void> _addToQueue(BuildContext context, WidgetRef ref) async {
    final bookId = ref.read(currentBookIdProvider);
    if (bookId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final chapters = selectedChapters.value.toList();
    await ref
        .read(translationQueueProvider.notifier)
        .add(
          bookId: bookId,
          chapterIndices: chapters,
          translateMetadata: selectedMetadata.value,
        );
    selectedChapters.value = {};
    selectedMetadata.value = false;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          chapters.isEmpty
              ? 'Queued the book\'s title and chapter titles.'
              : 'Queued ${chapters.length} '
                    'chapter${chapters.length == 1 ? '' : 's'}. They are '
                    'translated after the current run.',
        ),
      ),
    );
  }

  void _startTranslation(WidgetRef ref) {
    final epubPath = ref.read(epubPathProvider);
    // The project's glossary is used; a glossary file is added to it from
    // the project card, not read again for each run.
    ref
        .read(translationStateProvider.notifier)
        .startTranslation(
          epubPath: epubPath!,
          yamlPath: null,
          selectedChapterIndices: selectedChapters.value.toList(),
          translateMetadata: selectedMetadata.value,
        );
  }

  void _exportEpub(BuildContext context, WidgetRef ref) async {
    try {
      // Use the translated book title as the suggested file name, falling back
      // to 'translated_book' if the title hasn't been translated yet.
      final bookTitle = await ref.read(translatedBookTitleProvider.future);

      // Get chapter numbers for the filename
      String chapterSuffix = '';
      final epubPath = ref.read(epubPathProvider);
      if (epubPath != null) {
        final bookId = bookIdForPath(epubPath);

        try {
          final repository = ref.read(translationRepositoryProvider);
          final chapters = await repository.getTranslatedChaptersForBook(
            bookId,
          );

          if (chapters.isNotEmpty) {
            // Extract chapter numbers from titles
            final chapterNumbers = chapters
                .map((ch) => _extractFirstChapterNumberFromTitle(ch.title))
                .whereType<int>()
                .toList();

            if (chapterNumbers.isNotEmpty) {
              chapterNumbers.sort();
              final firstNum = chapterNumbers.first;
              final lastNum = chapterNumbers.last;
              chapterSuffix = ' [$firstNum-$lastNum]';
            }
          }
        } catch (_) {
          // If we can't fetch chapters, just proceed without the suffix
        }
      }

      final saved = await saveFileWith(
        dialogTitle: 'Save Translated EPUB',
        fileName: safeFileName(
          bookTitle,
          suffix: bookTitle.trim().isEmpty ? '' : chapterSuffix,
          extension: 'epub',
          fallback: 'translated_book',
        ),
        extension: 'epub',
        write: (path) => ref
            .read(translationStateProvider.notifier)
            .exportTranslation(outputPath: path),
      );

      if (saved != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('EPUB exported successfully to: $saved')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to export EPUB: $e')));
      }
    }
  }

  String _getValidationMessage(WidgetRef ref) {
    final epubPath = ref.watch(epubPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);
    if (epubPath == null) {
      return 'Please select an input file';
    }
    if (!epubPathValid) {
      return 'Input file not found. Please reselect the file';
    }
    if (selectedChapters.value.isEmpty) {
      return 'Please select at least one chapter';
    }
    return 'Please enter your API key';
  }

  int? _extractFirstChapterNumberFromTitle(String title) {
    final match = RegExp(r'(\d+)').firstMatch(title);
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }
}
