import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/settings_provider.dart';
import '../widgets/file_input_section.dart';
import '../widgets/chapter_selection_widget.dart';
import '../widgets/cost_estimate_widget.dart';
import '../widgets/progress_indicator_widget.dart';
import '../widgets/action_buttons_widget.dart';
import '../providers/translation_state_provider.dart';
import '../../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../data/models/translation_batch.dart' as models;
import '../../../settings/presentation/screens/settings_screen.dart';

/// Generates a deterministic hash from a string path
String _generateBookId(String path) {
  // Normalize path to lowercase for case-insensitive file systems (Windows)
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

class TranslationScreen extends HookConsumerWidget {
  const TranslationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedChapters = useState<Set<int>>({});
    final selectedMetadata = useState<bool>(false);
    final batches = useState<List<models.TranslationBatch>>([]);

    // Watch epubPath and reset selection when book changes
    final epubPath = ref.watch(epubPathProvider);
    useEffect(() {
      selectedChapters.value = {};
      selectedMetadata.value = false;
      batches.value = [];
      // Reset translation state when book changes
      ref.invalidate(translationStateProvider);
      return null;
    }, [epubPath]);

    // Group selected chapters back into batches for cost estimation
    final selectedBatchesList = useMemoized(() {
      return _groupChaptersByBatch(selectedChapters.value, batches.value, selectedMetadata.value);
    }, [batches.value, selectedChapters.value, selectedMetadata.value]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Novel Translator'),
        actions: [
          IconButton(
            icon: const Icon(Icons.book),
            tooltip: 'Manage Glossary',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => const GlossaryEditorDialog(),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () {
               Navigator.of(context).push(
                 MaterialPageRoute<void>(
                   builder: (_) => const SettingsScreen(),
                 ),
               );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // File Input Section
            const FileInputSection(),
            const SizedBox(height: 16),

            // Batch Selection
            Consumer(
              builder: (context, ref, child) {
                final epubPath = ref.watch(epubPathProvider);
                return epubPath != null
                    ? BatchSelectionWidget(
                        epubPath: epubPath,
                        selectedChapters: selectedChapters,
                        selectedMetadata: selectedMetadata,
                        bookId: _generateBookId(epubPath),
                        onBatchesLoaded: (loadedBatches) =>
                            batches.value = loadedBatches,
                      )
                    : const SizedBox.shrink();
              },
            ),
            const SizedBox(height: 16),

            // Cost Estimate
            if (selectedChapters.value.isNotEmpty)
              CostEstimateWidget(
                selectedBatches: selectedBatchesList,
              ),
            const SizedBox(height: 16),

            // Progress Indicator
            const ProgressIndicatorWidget(),
            const SizedBox(height: 16),

            // Action Buttons
            ActionButtonsWidget(
              selectedChapters: selectedChapters,
              selectedMetadata: selectedMetadata,
            ),
          ],
        ),
      ),
    );
  }

  List<models.TranslationBatch> _groupChaptersByBatch(
      Set<int> chapterIndices, List<models.TranslationBatch> allBatches, bool translateMetadata) {
    final result = <models.TranslationBatch>[];

    // First, add metadata batch if requested
    if (translateMetadata) {
      final metadataBatch = allBatches.where((batch) => batch.batchType == 'metadata').firstOrNull;
      if (metadataBatch != null) {
        result.add(metadataBatch);
      }
    }

    // Then add content batches with selected chapters
    if (chapterIndices.isNotEmpty) {
      for (final batch in allBatches) {
        if (batch.batchType == 'metadata') continue; // Skip metadata, already handled
        final selectedChaptersInBatch = batch.chapters.where((ch) {
          final chapterIndex = _parseChapterIndex(ch.id);
          return chapterIndex != null && chapterIndices.contains(chapterIndex);
        }).toList();

        if (selectedChaptersInBatch.isNotEmpty) {
          // Create a new batch with only selected chapters
          result.add(models.TranslationBatch(
            id: batch.id,
            label: batch.label,
            pageIds: selectedChaptersInBatch.map((ch) => ch.id).toList(),
            chapters: selectedChaptersInBatch,
            pageCount: selectedChaptersInBatch.length,
            approxContentLength: selectedChaptersInBatch.fold<int>(
              0,
              (sum, ch) => sum + ch.htmlContent.length,
            ),
            batchType: batch.batchType,
          ));
        }
      }
    }

    return result;
  }

  /// Parse chapter index from chapter ID
  /// Handles formats: ch_000, front_000, ch_000_part_1, chapter_X, page_X
  int? _parseChapterIndex(String chapterId) {
    try {
      // Remove _part_X suffix if present
      String cleanId = chapterId.split('_part_').first;

      // Extract numeric portion using regex
      // Matches: ch_123, front_456, chapter_789, page_012, or just numbers
      final match =
          RegExp(r'(?:ch_|front_|chapter_|page_)?(\d+)').firstMatch(cleanId);
      if (match != null && match.group(1) != null) {
        return int.parse(match.group(1)!);
      }

      // Try direct integer parse as fallback
      return int.tryParse(cleanId);
    } catch (e) {
      return null;
    }
  }
}
