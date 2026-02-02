import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/database/app_database.dart';
import '../widgets/file_input_section.dart';
import '../widgets/chapter_selection_widget.dart';
import '../widgets/cost_estimate_widget.dart';
import '../widgets/progress_indicator_widget.dart';
import '../widgets/action_buttons_widget.dart';
import '../providers/translation_state_provider.dart';
import '../../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../data/models/translation_batch.dart' as models;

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
              _showSettingsDialog(context, ref);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // API Key Configuration Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Configuration',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildApiKeyField(ref),
                    const SizedBox(height: 16),
                    _buildProviderSelector(ref),
                    const SizedBox(height: 16),
                    _buildModelSelector(ref),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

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

  Widget _buildApiKeyField(WidgetRef ref) {
    final apiKey = ref.watch(apiKeyProvider);
    final aiProvider = ref.watch(aiProviderProvider);
    final isLocalProvider = aiProvider == AIProviderType.kobolcpp ||
        aiProvider == AIProviderType.fakeai;

    return TextField(
      decoration: InputDecoration(
        labelText: 'API Key',
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.key),
        hintText: isLocalProvider ? 'Not required for local providers' : null,
      ),
      obscureText: true,
      enabled: !isLocalProvider,
      controller: TextEditingController(text: apiKey ?? ''),
      onChanged: (value) {
        ref.read(apiKeyProvider.notifier).state = value;
      },
    );
  }

  Widget _buildProviderSelector(WidgetRef ref) {
    final selectedProvider = ref.watch(aiProviderProvider);

    return DropdownButtonFormField<AIProviderType>(
      initialValue: selectedProvider,
      decoration: const InputDecoration(
        labelText: 'AI Provider',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.cloud),
      ),
      items: AIProviderType.values.map((provider) {
        return DropdownMenuItem(
          value: provider,
          child: Text(provider.name.toUpperCase()),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          ref.read(aiProviderProvider.notifier).state = value;
        }
      },
    );
  }

  Widget _buildModelSelector(WidgetRef ref) {
    final selectedModel = ref.watch(selectedModelProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final modelsNotifier = ref.read(availableModelsProvider.notifier);

    Widget buildReloadButton({String tooltip = 'Reload models'}) {
      return IconButton(
        icon: const Icon(Icons.refresh),
        onPressed: () => modelsNotifier.fetchModels(),
        tooltip: tooltip,
      );
    }

    return availableModels.when(
      data: (models) {
        if (models.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Model',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.psychology),
                  helperText: 'Click load button to fetch models',
                ),
                enabled: false,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: buildReloadButton(tooltip: 'Load models'),
              ),
            ],
          );
        }

        // Update selectedModel if it's not in the available models
        if (!models.contains(selectedModel)) {
          Future(() =>
              ref.read(selectedModelProvider.notifier).state = models.first);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: models.contains(selectedModel)
                  ? selectedModel
                  : models.first,
              decoration: const InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.psychology),
              ),
              items: models.map((model) {
                return DropdownMenuItem(
                  value: model,
                  child: Text(model),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  ref.read(selectedModelProvider.notifier).state = value;
                }
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: buildReloadButton(),
            ),
          ],
        );
      },
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: const [
          LinearProgressIndicator(),
          SizedBox(height: 8),
        ],
      ),
      error: (error, stack) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            decoration: InputDecoration(
              labelText: 'Model',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.psychology),
              errorText: 'Failed to load models: ${error.toString()}',
            ),
            enabled: false,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: buildReloadButton(tooltip: 'Retry loading models'),
          ),
        ],
      ),
    );
  }

  void _showSettingsDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Settings'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Settings dialog coming soon...'),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.delete_forever),
              label: const Text('Reset database (wipe all data)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () async {
                // Confirm destructive action
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Confirm Reset'),
                    content: const Text(
                        'This will delete all application data and cannot be undone. Continue?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('Cancel')),
                      TextButton(
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('Delete',
                              style: TextStyle(color: Colors.red))),
                    ],
                  ),
                );

                if (confirm != true) return;

                try {
                  // Fully reset the database: close, delete, recreate
                  await AppDatabase.resetDatabase();

                  // Invalidate provider to ensure fresh database instance
                  ref.invalidate(databaseProvider);
                  // Re-read to eagerly open the new database now
                  ref.read(databaseProvider);

                  if (context.mounted) {
                    Navigator.of(context).pop(); // close settings dialog
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Database reset completed')));
                  }
                } catch (e) {
                  final errorMessage = e.toString();
                  if (context.mounted) {
                    Navigator.of(context).pop(); // close settings dialog
                    
                    if (errorMessage.contains('being used by another process') || 
                        errorMessage.contains('errno = 32')) {
                      // File is locked - show message to restart app
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Database file is in use. Please restart the app to complete the reset.')));
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('Failed to reset database: $e')));
                    }
                  }
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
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
