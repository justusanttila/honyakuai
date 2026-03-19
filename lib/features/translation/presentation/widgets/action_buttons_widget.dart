import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/translation_state.dart';
import '../providers/chapter_status_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/translation_providers.dart';

class ActionButtonsWidget extends HookConsumerWidget {
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;

  const ActionButtonsWidget({
    super.key,
    required this.selectedChapters,
    required this.selectedMetadata,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translationState = ref.watch(translationStateProvider);
    final apiKey = ref.watch(apiKeyProvider);
    final aiProvider = ref.watch(aiProviderProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final epubPath = ref.watch(epubPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);

    // Compute book ID from epub path for checking translated chapters
    String? bookId;
    if (epubPath != null) {
      final normalizedPath = epubPath.toLowerCase();
      var hash = 5381;
      for (var i = 0; i < normalizedPath.length; i++) {
        hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i);
      }
      bookId = hash.abs().toString();
    }

    // Check if any translated chapters exist
    final hasTranslatedChapters = bookId != null
        ? ref.watch(hasTranslatedChaptersProvider(bookId)).maybeWhen(
            data: (hasChapters) => hasChapters,
            orElse: () => false,
          )
        : false;

    final requiresApiKey = aiProvider != AIProviderType.kobolcpp &&
        aiProvider != AIProviderType.fakeai;
    final hasModels = availableModels.maybeWhen(
      data: (models) => models.isNotEmpty,
      orElse: () => false,
    );
    final canStart = epubPath != null &&
        epubPathValid &&
        (selectedChapters.value.isNotEmpty || selectedMetadata.value) &&
        (!requiresApiKey || (apiKey != null && apiKey.isNotEmpty)) &&
        hasModels;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            translationState.maybeWhen(
              idle: () => hasTranslatedChapters
                  ? Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Start Translation'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.all(16),
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: canStart ? () => _startTranslation(ref) : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.file_download),
                            label: const Text('Export Partial'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.all(16),
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _exportEpub(context, ref),
                          ),
                        ),
                      ],
                    )
                  : ElevatedButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start Translation'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: canStart ? () => _startTranslation(ref) : null,
                    ),
              translating: (_, __, ___, ____, _____) => Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.pause),
                          label: const Text('Pause'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            ref
                                .read(translationStateProvider.notifier)
                                .pauseTranslation();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.stop),
                          label: const Text('Cancel'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            ref
                                .read(translationStateProvider.notifier)
                                .cancelTranslation();
                          },
                        ),
                      ),
                    ],
                  ),
                  if (hasTranslatedChapters) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.file_download),
                      label: const Text('Export Partial Translation'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _exportEpub(context, ref),
                    ),
                  ],
                ],
              ),
              paused: (_, __, ___, ____) => Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Resume'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            ref
                                .read(translationStateProvider.notifier)
                                .resumeTranslation();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.stop),
                          label: const Text('Cancel'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            ref
                                .read(translationStateProvider.notifier)
                                .cancelTranslation();
                          },
                        ),
                      ),
                    ],
                  ),
                  if (hasTranslatedChapters) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.file_download),
                      label: const Text('Export Partial Translation'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _exportEpub(context, ref),
                    ),
                  ],
                ],
              ),
              completed: (_, __) => Column(
                children: [
                  ElevatedButton.icon(
                    icon: const Icon(Icons.file_download),
                    label: const Text('Export EPUB'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _exportEpub(context, ref),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Start New Translation'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                    onPressed: () {
                      ref
                          .read(translationStateProvider.notifier)
                          .cancelTranslation();
                    },
                  ),
                ],
              ),
              orElse: () => Column(
                children: [
                  ElevatedButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start Translation'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: canStart ? () => _startTranslation(ref) : null,
                  ),
                  if (hasTranslatedChapters) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.file_download),
                      label: const Text('Export Partial Translation'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _exportEpub(context, ref),
                    ),
                  ],
                ],
              ),
            ),
            if (!canStart &&
                translationState.maybeWhen(
                  idle: () => true,
                  orElse: () => false,
                )) ...[
              const SizedBox(height: 8),
              Text(
                _getValidationMessage(ref),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.red,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _startTranslation(WidgetRef ref) {
    final epubPath = ref.read(epubPathProvider);
    final yamlPath = ref.read(yamlPathProvider);
    ref.read(translationStateProvider.notifier).startTranslation(
          epubPath: epubPath!,
          yamlPath: yamlPath,
          selectedChapterIndices: selectedChapters.value.toList(),
          translateMetadata: selectedMetadata.value,
        );
  }

  void _exportEpub(BuildContext context, WidgetRef ref) async {
    try {
      // Use the translated book title as the suggested file name, falling back
      // to 'translated_book' if the title hasn't been translated yet.
      final bookTitle = await ref.read(translatedBookTitleProvider.future);
      final safeTitle = bookTitle
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_') // sanitize for filenames
          .trim();
      
      // Get chapter numbers for the filename
      String chapterSuffix = '';
      final epubPath = ref.read(epubPathProvider);
      if (epubPath != null) {
        final normalizedPath = epubPath.toLowerCase();
        var hash = 5381;
        for (var i = 0; i < normalizedPath.length; i++) {
          hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i);
        }
        final bookId = hash.abs().toString();
        
        try {
          final repository = ref.read(translationRepositoryProvider);
          final chapters = await repository.getTranslatedChaptersForBook(bookId);
          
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
      
      final defaultName = safeTitle.isEmpty ? 'translated_book' : '$safeTitle$chapterSuffix';

      // Pick save location
      final result = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Translated EPUB',
        fileName: '$defaultName.epub',
        type: FileType.custom,
        allowedExtensions: ['epub'],
      );

      if (result != null) {
        // Ensure the file has .epub extension
        String outputPath = result;
        if (!outputPath.toLowerCase().endsWith('.epub')) {
          outputPath += '.epub';
        }

        // Call export method
        await ref.read(translationStateProvider.notifier).exportTranslation(
              outputPath: outputPath,
            );

        // Show success message
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('EPUB exported successfully to: $outputPath')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export EPUB: $e')),
        );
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
