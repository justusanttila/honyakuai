import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:epubx/epubx.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import '../../../../services/app_logger.dart';
import '../../../translation/data/models/translation_batch.dart';
import '../../../translation/data/models/translatable_chapter.dart';
import '../providers/chapter_status_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';

class BatchSelectionWidget extends HookConsumerWidget {
  final String epubPath;
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;
  final ValueChanged<List<TranslationBatch>>? onBatchesLoaded;
  final String bookId;

  const BatchSelectionWidget({
    super.key,
    required this.epubPath,
    required this.selectedChapters,
    required this.selectedMetadata,
    this.onBatchesLoaded,
    required this.bookId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batches = useState<List<TranslationBatch>>([]);
    final selectAll = useState<bool>(false);
    final isLoading = useState<bool>(true);
    final errorMessage = useState<String?>(null);

    // Watch translated chapters from database
    final translatedChaptersAsync =
        ref.watch(translatedChaptersProvider(bookId));

    // Watch translated batches from database
    final translatedBatchesAsync = ref.watch(translatedBatchesProvider(bookId));

    // Watch batches that failed in the current run and should be shown in red.
    final failedBatches = ref.watch(failedBatchIndicesProvider(bookId));

    // Automatically deselect chapters that become translated
    useEffect(() {
      translatedChaptersAsync.whenData((translatedSet) {
        // Remove any translated chapters from selection
        final currentSelection = selectedChapters.value;
        final updatedSelection = currentSelection.difference(translatedSet);
        if (updatedSelection.length != currentSelection.length) {
          // Defer the update to avoid calling setState during build
          WidgetsBinding.instance.addPostFrameCallback((_) {
            selectedChapters.value = updatedSelection;
          });
        }
      });
      return null; // No cleanup needed
    }, [translatedChaptersAsync]);

    // Automatically deselect metadata when it becomes translated
    final previousMetadataTranslated = useRef<bool>(false);
    useEffect(() {
      translatedBatchesAsync.whenData((translatedBatchSet) {
        // Check if metadata batch is translated
        final metadataBatch = batches.value.where((batch) => batch.batchType == 'metadata').firstOrNull;
        final isMetadataTranslated = metadataBatch != null && translatedBatchSet.contains(metadataBatch.id);
        
        // Only deselect if metadata just became translated (not if it was already translated)
        if (isMetadataTranslated && !previousMetadataTranslated.value && selectedMetadata.value) {
          // Defer the update to avoid calling setState during build
          WidgetsBinding.instance.addPostFrameCallback((_) {
            selectedMetadata.value = false;
          });
        }
        
        // Update previous state
        previousMetadataTranslated.value = isMetadataTranslated;
      });
      return null; // No cleanup needed
    }, [translatedBatchesAsync, batches.value]);

    Future<void> loadBatches() async {
      final orchestrator = ref.watch(translationOrchestratorProvider);
      if (orchestrator == null) {
        errorMessage.value = 'No AI model selected';
        isLoading.value = false;
        return;
      }
      
      isLoading.value = true;
      errorMessage.value = null;
      try {

        // First check if book data already exists in database
        final existingBook =
            await orchestrator.translationRepository.getBook(bookId);
        final existingChapters = existingBook != null
            ? await orchestrator.translationRepository.getChaptersByBook(bookId)
            : [];

        if (existingChapters.isNotEmpty) {
          // Book already loaded in database, use existing data

          // Get existing batches
          final existingBatches = await orchestrator.translationRepository
              .getBatchesForBook(bookId);

          // Get chapters with translated titles
          final allChapters = await orchestrator.translationRepository.getChaptersByBook(bookId);
          final chapterTranslatedTitles = <int, String>{};
          for (final chapter in allChapters) {
            if (chapter.translatedTitle.isNotEmpty) {
              chapterTranslatedTitles[chapter.chapterIndex] = chapter.translatedTitle;
            }
          }

          if (existingBatches.isNotEmpty) {
            // Convert database batches to model batches with chapters populated
            final createdBatches = <TranslationBatch>[];
            for (final dbBatch in existingBatches) {
              // Get chapters for this batch
              final dbChapters = await orchestrator.translationRepository
                  .getTranslatedChaptersForBatch(dbBatch.id);
              
              // Convert database chapters to model chapters
              final modelChapters = dbChapters.map((dbChapter) {
                List<String> imageRefs = [];
                try {
                  imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
                } catch (e) {
                  // If parsing fails, use empty list
                  AppLogger().w('Failed to parse imageRefs for chapter ${dbChapter.chapterIndex}: $e');
                }

                // Use translated title only if available
                final translatedTitle = chapterTranslatedTitles[dbChapter.chapterIndex];
                final title = (translatedTitle != null && translatedTitle.isNotEmpty)
                    ? translatedTitle
                    : dbChapter.title;

                // Fetch batches to get original content
                return TranslatableChapter(
                  id: 'chapter_${dbChapter.chapterIndex}',
                  title: title,
                  htmlContent: '', // Will be populated from batches
                  htmlPrefix: dbChapter.htmlPrefix,
                  htmlSuffix: dbChapter.htmlSuffix,
                  imageRefs: imageRefs,
                  originalFilename: dbChapter.originalFilename,
                  pageType: 'chapter', // Default
                  sourceHref: dbChapter.sourceHref,
                );
              }).toList();

              final modelBatch = TranslationBatch(
                id: dbBatch.batchIndex,
                label: 'Batch ${dbBatch.batchIndex}',
                pageIds: modelChapters.map((ch) => ch.id).toList(),
                chapters: modelChapters,
                pageCount: modelChapters.length,
                approxContentLength: dbBatch.originalText.length,
                batchType: dbBatch.batchType,
              );
              createdBatches.add(modelBatch);
            }

            batches.value = createdBatches;
            onBatchesLoaded?.call(createdBatches);

            // If no chapters were loaded from database, fall back to EPUB extraction
            if (createdBatches.every((batch) => batch.chapters.isEmpty)) {
              AppLogger().w('No chapters loaded from database for existing batches, falling back to EPUB extraction');
            } else {
              return;
            }
          } else {
            // Chapters exist but no batches yet - load chapters from DB and build batches
            final dbChapters = await orchestrator.translationRepository
                .getChaptersByBook(bookId);
            
            if (dbChapters.isNotEmpty) {
              // Convert to TranslatableChapter objects
              final translatableChapters = dbChapters.map((dbChapter) {
                List<String> imageRefs = [];
                try {
                  imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
                } catch (e) {
                  // If parsing fails, use empty list
                  AppLogger().w('Failed to parse imageRefs for chapter ${dbChapter.chapterIndex}: $e');
                }

                // Use translated title if available
                final translatedTitle = chapterTranslatedTitles[dbChapter.chapterIndex];
                final title = (translatedTitle != null && translatedTitle.isNotEmpty)
                    ? translatedTitle
                    : dbChapter.title;

                return TranslatableChapter(
                  id: 'chapter_${dbChapter.chapterIndex}',
                  title: title,
                  htmlContent: '', // Will be populated from batches
                  htmlPrefix: dbChapter.htmlPrefix,
                  htmlSuffix: dbChapter.htmlSuffix,
                  imageRefs: imageRefs,
                  originalFilename: dbChapter.originalFilename,
                  pageType: 'chapter',
                  sourceHref: dbChapter.sourceHref,
                );
              }).toList();

              // Create a simple batch with all chapters (for restart scenario)
              final createdBatches = <TranslationBatch>[];
              if (translatableChapters.isNotEmpty) {
                final batch = TranslationBatch(
                  id: 0,
                  label: 'All Chapters',
                  pageIds: translatableChapters.map((ch) => ch.id).toList(),
                  chapters: translatableChapters,
                  pageCount: translatableChapters.length,
                  approxContentLength: translatableChapters.fold<int>(
                    0, 
                    (sum, ch) => sum + ch.htmlContent.length
                  ),
                  batchType: 'content',
                );
                createdBatches.add(batch);
              }

              batches.value = createdBatches;
              onBatchesLoaded?.call(createdBatches);
              return;
            }
          }
          // If we get here, fall through to EPUB parsing
        }

        // No existing data in database, need to extract from input file
        final file = File(epubPath);

        // Check if file exists before trying to read it
        if (!await file.exists()) {
          throw Exception(
              'Input file not found: $epubPath. Please ensure the file exists or load a different book.');
        }

        // Find the appropriate parser for this file
        final parser = InputStyleRegistry.findForFile(epubPath);
        if (parser == null) {
          throw Exception(
              'Unsupported file format: $epubPath. Please select a supported input format.');
        }

        // Parse the file and extract chapters
        final parseResult = await parser.parse(epubPath).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException('File parsing timed out'),
        );

        final extractedChapters = parseResult.chapters;

        // Build metadata map
        final metadata = <String, String>{
          'title': parseResult.title,
          'author': 'Unknown',
        };

        // For EPUB files, also get metadata from the EPUB book if available
        EpubBook? sourceBook;
        if (parser.id == 'epub') {
          final bytes = await file.readAsBytes();
          sourceBook = await EpubReader.readBook(bytes);
          final epubMetadata = orchestrator.extractMetadata(sourceBook);
          metadata.addAll(epubMetadata);
        }

        // Save chapters to database on initial load
        final chapterIdMap = await orchestrator.saveChaptersToDatabase(
          bookId: bookId,
          chapters: extractedChapters,
          bookMetadata: metadata,
        );

        // Create intelligent batches
        final batchBuilder = EpubBatchBuilder();
        final createdBatches = await batchBuilder.buildTranslationBatches(
          allPages: extractedChapters,
          bookTitle: metadata['title'] ?? 'Unknown',
          bookAuthor: metadata['author'] ?? 'Unknown',
          oneChapterPerContentBatch: parser.id == 'syosetu_html',
        );

        // Save batches to database with chapter mappings
        await orchestrator.saveBatchesToDatabase(
          bookId: bookId,
          batches: createdBatches,
          chapterIdMap: chapterIdMap,
        );

        batches.value = createdBatches;
        onBatchesLoaded?.call(createdBatches);
      } catch (e) {
        AppLogger().e('Error loading batches: $e');
        
        // If database connection error, retry on the same instance
        if (e.toString().contains('Can\'t re-open a database after closing it') ||
            e.toString().contains('database connection') ||
            e.toString().contains('Bad state')) {
          AppLogger().i('Database connection issue detected, retrying on same instance');
          // Wait a bit before retry
          await Future.delayed(const Duration(milliseconds: 100));
          
          // Try to reload with same database instance
          try {
            await loadBatches();
            return;
          } catch (retryError) {
            AppLogger().e('Retry also failed: $retryError');
          }
        }
        
        errorMessage.value = e.toString();
        // On error, create fallback batch
        batches.value = [
          TranslationBatch(
            id: 0,
            label: 'Full Content',
            pageIds: ['fallback'],
            chapters: [],
            pageCount: 1,
            approxContentLength: 1000,
            batchType: 'content',
          )
        ];
        onBatchesLoaded?.call(batches.value);
      } finally {
        isLoading.value = false;
      }
    }

    useEffect(() {
      loadBatches();
      return null;
    }, [epubPath]);

    // Get all chapters across all batches
    final allChapters = useMemoized(() {
      return batches.value
          .expand((batch) =>
              batch.chapters.map((ch) => (batch: batch, chapter: ch)))
          .toList();
    }, [batches.value]);

    // Count selected batches (a batch is considered selected if any of its chapters
    // are present in `selectedChapters`, or if it's a metadata batch and selectedMetadata is true).
    // This keeps the left-hand number in the UI consistent with the total batch count which is measured in
    // batches rather than individual chapters.
    final selectedBatchCount = batches.value.where((batch) {
      if (batch.batchType == 'metadata') {
        return selectedMetadata.value;
      }
      final batchChapterIndices = batch.getChapterIndices();
      return batchChapterIndices
          .any((index) => selectedChapters.value.contains(index));
    }).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chapter Selection',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Reset All button (only show if there are translated batches)
                    translatedBatchesAsync.maybeWhen(
                      data: (translatedBatches) => translatedBatches.isNotEmpty
                          ? TextButton.icon(
                              icon: const Icon(Icons.delete_sweep, size: 18),
                              label: const Text('Reset All'),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                              onPressed: () => _showResetAllDialog(
                                  context, ref, translatedBatches.length),
                            )
                          : const SizedBox.shrink(),
                      orElse: () => const SizedBox.shrink(),
                    ),
                    TextButton.icon(
                      icon: Icon(
                          selectAll.value ? Icons.deselect : Icons.select_all),
                      label:
                          Text(selectAll.value ? 'Deselect All' : 'Select All'),
                      onPressed: () {
                        translatedChaptersAsync.whenData((translatedSet) {
                          if (selectAll.value) {
                            // Deselect all chapters and metadata
                            selectedChapters.value = {};
                            selectedMetadata.value = false;
                          } else {
                            // Select all untranslated chapters
                            final untranslatedIndices = <int>{};
                            for (final item in allChapters) {
                              final chapterIndex =
                                  _parseChapterIndex(item.chapter.id);
                              if (chapterIndex != null &&
                                  !translatedSet.contains(chapterIndex)) {
                                untranslatedIndices.add(chapterIndex);
                              }
                            }
                            selectedChapters.value = untranslatedIndices;

                            // Select metadata if it's not translated
                            final metadataBatch = batches.value
                                .where((batch) => batch.batchType == 'metadata')
                                .firstOrNull;
                            if (metadataBatch != null &&
                                !translatedBatchesAsync.maybeWhen(
                                  data: (translatedBatches) =>
                                      translatedBatches.contains(metadataBatch.id),
                                  orElse: () => false,
                                )) {
                              selectedMetadata.value = true;
                            }
                          }
                          selectAll.value = !selectAll.value;
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (isLoading.value)
              const Center(
                child: CircularProgressIndicator(),
              )
            else if (errorMessage.value != null)
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 48),
                    const SizedBox(height: 8),
                    Text(
                      'Failed to load chapters',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      errorMessage.value!,
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: loadBatches,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            else if (batches.value.isNotEmpty)
              translatedChaptersAsync.when(
                data: (translatedChapters) => translatedBatchesAsync.when(
                  data: (translatedBatches) => _buildChapterList(context, ref,
                      batches.value, translatedChapters, translatedBatches, failedBatches),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, stack) {
                    AppLogger()
                        .e('Error loading batch translation status: $err');
                    return Center(
                      child:
                          Text('Error loading batch translation status: $err'),
                    );
                  },
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) {
                  AppLogger().e('Error loading translation status: $err');
                  return Center(
                    child: Text('Error loading translation status: $err'),
                  );
                },
              )
            else
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.book, color: Colors.grey, size: 48),
                    const SizedBox(height: 8),
                    const Text(
                      'No chapters found',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'This EPUB may contain only front matter (TOC, copyright, etc.) or have an unusual structure.',
                      style: TextStyle(color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: loadBatches,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            translatedChaptersAsync.when(
              data: (translatedChapters) => translatedBatchesAsync.when(
                data: (translatedBatches) => Text(
                  allChapters.isNotEmpty
                      ? '$selectedBatchCount of ${batches.value.length} batches selected (${translatedBatches.length} already translated)'
                      : 'No chapters available',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                loading: () => Text(
                  allChapters.isNotEmpty
                      ? '$selectedBatchCount of ${batches.value.length} batches selected (loading...)'
                      : 'No chapters available',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                error: (err, stack) => Text(
                  allChapters.isNotEmpty
                      ? '$selectedBatchCount of ${batches.value.length} batches selected (error loading status)'
                      : 'No chapters available',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              loading: () => Text(
                allChapters.isNotEmpty
                    ? '${selectedChapters.value.length} chapters selected'
                    : 'No chapters available',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              error: (err, stack) => Text(
                allChapters.isNotEmpty
                    ? '${selectedChapters.value.length} chapters selected'
                    : 'No chapters available',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChapterList(
      BuildContext context,
      WidgetRef ref,
      List<TranslationBatch> batches,
      Set<int> translatedChapters,
      Set<int> translatedBatches,
      Set<int> failedBatches) {
    // Analyze structure: determine if we should show batches or chapters
    final items = _groupItemsForDisplay(batches, translatedChapters);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Chapter/batch items
        ...items.map((item) {
          if (item.isBatchLevel) {
            // Display batch-level item (when batch has multiple chapters)
            return _buildBatchItem(
                context, ref, item, translatedChapters, translatedBatches, failedBatches);
          } else if (item.isMetadata) {
            // Display metadata item
            return _buildMetadataItem(context, ref, item, translatedBatches, failedBatches);
          } else {
            // Display chapter-level item (when chapter spans multiple batches)
            return _buildChapterItem(
                context, ref, item, translatedChapters, translatedBatches, failedBatches);
          }
        }),
      ],
    );
  }

  /// Group items for display based on structure
  List<_DisplayItem> _groupItemsForDisplay(
      List<TranslationBatch> batches, Set<int> translatedSet) {
    final items = <_DisplayItem>[];

    // First, collect all chapter indices and check for splits
    final chapterToBatches = <int, List<TranslationBatch>>{};
    final batchToChapters = <TranslationBatch, List<int>>{};

    for (final batch in batches) {
      final chapterIndices = <int>[];
      for (final chapter in batch.chapters) {
        final index = _parseChapterIndex(chapter.id);
        if (index != null) {
          chapterIndices.add(index);
          chapterToBatches.putIfAbsent(index, () => []).add(batch);
        }
      }
      batchToChapters[batch] = chapterIndices.toSet().toList();
    }

    final processedChapters = <int>{};
    final processedBatches = <TranslationBatch>{};

    // First, add metadata batches
    for (final batch in batches) {
      if (batch.batchType == 'metadata') {
        items.add(_DisplayItem(
          isBatchLevel: false,
          isMetadata: true,
          label: batch.label,
          batch: batch,
          chapterIndices: [], // Metadata doesn't have chapter indices
        ));
        processedBatches.add(batch);
      }
    }

    for (final batch in batches) {
      if (processedBatches.contains(batch)) continue;

      final chapterIndices = batchToChapters[batch] ?? [];

      // Case 1: Batch has multiple chapters → show as batch
      if (chapterIndices.length > 1) {
        items.add(_DisplayItem(
          isBatchLevel: true,
          label: batch.label,
          batch: batch,
          chapterIndices: chapterIndices,
        ));
        processedBatches.add(batch);
        processedChapters.addAll(chapterIndices);
      }
      // Case 2: Batch has one chapter → check if chapter spans multiple batches
      else if (chapterIndices.length == 1) {
        final chapterIndex = chapterIndices.first;

        if (processedChapters.contains(chapterIndex)) continue;

        final batchesForChapter = chapterToBatches[chapterIndex] ?? [];

        // Chapter spans multiple batches → show as chapter
        if (batchesForChapter.length > 1) {
          // Get the chapter title from first batch
          final firstChapter = batch.chapters.firstWhere(
            (ch) => _parseChapterIndex(ch.id) == chapterIndex,
          );

          items.add(_DisplayItem(
            isBatchLevel: false,
            label: firstChapter.title,
            chapterIndices: [chapterIndex],
            batches: batchesForChapter,
          ));

          processedChapters.add(chapterIndex);
          processedBatches.addAll(batchesForChapter);
        }
        // Single chapter in single batch → show as chapter
        else {
          final chapter = batch.chapters.first;
          items.add(_DisplayItem(
            isBatchLevel: false,
            label: chapter.title,
            chapterIndices: [chapterIndex],
            batches: [batch],
          ));

          processedChapters.add(chapterIndex);
          processedBatches.add(batch);
        }
      }
    }

    return items;
  }

  Widget _buildBatchItem(BuildContext context, WidgetRef ref, _DisplayItem item,
      Set<int> translatedChapters, Set<int> translatedBatches, Set<int> failedBatches) {
    // Check if all chapters in batch are translated
    final allTranslated =
        item.chapterIndices.every(translatedChapters.contains);
    final anyTranslated = item.chapterIndices.any(translatedChapters.contains);
    final allSelected =
        item.chapterIndices.every(selectedChapters.value.contains);
    final isFailed = item.batch != null && failedBatches.contains(item.batch!.id);

    // Determine color based on translation status
    Color? chipColor;
    Color? backgroundColor;
    if (isFailed) {
      chipColor = Colors.white;
      backgroundColor = Colors.red;
    } else if (allTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.green;
    } else if (anyTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.orange;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: FilterChip(
              avatar: Icon(
                isFailed
                    ? Icons.error
                    : (allTranslated ? Icons.check_circle : Icons.folder),
                size: 16,
                color: chipColor,
              ),
              label: _buildChipLabel(
                context,
                '(${item.chapterIndices.length} chapters) ${item.label}',
              ),
              selected: allSelected,
              selectedColor: allTranslated ? Colors.green : backgroundColor,
              backgroundColor: anyTranslated
                  ? backgroundColor?.withAlpha((0.2 * 255).round())
                  : (isFailed ? Colors.red.withAlpha((0.2 * 255).round()) : null),
              disabledColor: backgroundColor?.withAlpha((0.3 * 255).round()),
                onSelected: (allTranslated || isFailed)
                  ? null
                  : (selected) {
                      final newSelection = Set<int>.from(selectedChapters.value);
                      if (selected) {
                        // Select all untranslated chapters in batch
                        for (final idx in item.chapterIndices) {
                          if (!translatedChapters.contains(idx)) {
                            newSelection.add(idx);
                          }
                        }
                      } else {
                        // Deselect all chapters in batch
                        newSelection.removeAll(item.chapterIndices);
                      }
                      selectedChapters.value = newSelection;
                    },
            ),
          ),
          if (anyTranslated || isFailed) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.refresh, size: 16),
              tooltip: isFailed ? 'Batch failed; reset and retry' : 'Reset batch translations',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              onPressed: () => _showResetBatchDialog(context, ref, item.label,
                  item.chapterIndices, translatedChapters),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChapterItem(
      BuildContext context,
      WidgetRef ref,
      _DisplayItem item,
      Set<int> translatedChapters,
      Set<int> translatedBatches,
      Set<int> failedBatches) {
    final chapterIndex = item.chapterIndices.first;
    final isTranslated = translatedChapters.contains(chapterIndex);
    final isSelected = selectedChapters.value.contains(chapterIndex);

    // Check if any batches for this chapter are translated
    final chapterBatchIndices = item.batches.map((b) => b.id).toSet();
    final translatedChapterBatches =
        chapterBatchIndices.intersection(translatedBatches);
    final anyBatchTranslated = translatedChapterBatches.isNotEmpty;
    final anyBatchFailed = item.batches.any((b) => failedBatches.contains(b.id));

    // Determine color based on translation status
    Color? chipColor;
    Color? backgroundColor;
    if (anyBatchFailed) {
      chipColor = Colors.white;
      backgroundColor = Colors.red;
    } else if (isTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.green;
    } else if (anyBatchTranslated) {
      chipColor = Colors.white;
      backgroundColor = Colors.orange;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: FilterChip(
              avatar: Icon(
                anyBatchFailed
                    ? Icons.error
                    : (isTranslated ? Icons.check_circle : Icons.article),
                size: 16,
                color: chipColor,
              ),
              label: _buildChipLabel(
                context,
                item.batches.length > 1
                    ? '(${item.batches.length} parts) ${item.label}'
                    : item.label,
              ),
              selected: isSelected,
              selectedColor: isTranslated ? Colors.green : backgroundColor,
              backgroundColor: anyBatchTranslated
                  ? backgroundColor?.withAlpha((0.2 * 255).round())
                  : (anyBatchFailed ? Colors.red.withAlpha((0.2 * 255).round()) : null),
              disabledColor: backgroundColor?.withAlpha((0.3 * 255).round()),
                onSelected: (isTranslated || anyBatchFailed)
                  ? null
                  : (selected) {
                      final newSelection = Set<int>.from(selectedChapters.value);
                      if (selected) {
                        newSelection.add(chapterIndex);
                      } else {
                        newSelection.remove(chapterIndex);
                      }
                      selectedChapters.value = newSelection;
                    },
            ),
          ),
          if (anyBatchTranslated || anyBatchFailed) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.refresh, size: 16),
              tooltip: anyBatchFailed ? 'Chapter failed; reset and retry' : 'Reset translation',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              onPressed: () => _showResetChapterDialog(
                  context, ref, item.label, chapterIndex),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetadataItem(BuildContext context, WidgetRef ref, _DisplayItem item,
      Set<int> translatedBatches, Set<int> failedBatches) {
    final batch = item.batch!;
    final isTranslated = translatedBatches.contains(batch.id);
    final isFailed = failedBatches.contains(batch.id);
    final isSelected = selectedMetadata.value;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: FilterChip(
              avatar: Icon(
                isFailed
                    ? Icons.error
                    : (isTranslated ? Icons.check_circle : Icons.info),
                size: 16,
                color: (isTranslated || isFailed) ? Colors.white : null,
              ),
              label: _buildChipLabel(
                context,
                'Book Metadata (title, author, chapter titles)',
              ),
              selected: isSelected,
                selectedColor: isFailed
                  ? Colors.red
                  : (isTranslated ? Colors.green : null),
                backgroundColor: isFailed
                  ? Colors.red.withAlpha((0.2 * 255).round())
                  : (isTranslated
                    ? Colors.green.withAlpha((0.2 * 255).round())
                    : null),
                disabledColor: (isFailed
                    ? Colors.red
                    : Colors.green)
                  .withAlpha((0.3 * 255).round()),
                onSelected: (isTranslated || isFailed)
                  ? null
                  : (selected) {
                      selectedMetadata.value = selected;
                    },
            ),
          ),
              if (isTranslated || isFailed) ...[
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.refresh, size: 16),
                tooltip: isFailed
                  ? 'Metadata failed; reset and retry'
                  : 'Reset metadata translation',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              onPressed: () => _showResetMetadataDialog(context, ref),
            ),
          ],
        ],
      ),
    );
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
      AppLogger().w('Failed to parse chapter index from ID: $chapterId');
      return null;
    }
  }

  /// Build a chip label that does not wrap.
  Widget _buildChipLabel(BuildContext context, String text) {
    return Text(
      text,
      softWrap: false,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  void _showResetChapterDialog(BuildContext context, WidgetRef ref,
      String chapterTitle, int chapterIndex) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Translation'),
        content: Text(
            'Are you sure you want to reset the translation for "$chapterTitle"? This action cannot be undone.'),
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
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Reset translation for "$chapterTitle"')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Failed to reset: $e'),
                        backgroundColor: Colors.red),
                  );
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

  void _showResetMetadataDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Metadata Translation'),
        content: const Text(
            'Are you sure you want to reset the translation for book metadata (title, author, chapter titles)? This action cannot be undone.'),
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Reset metadata translation')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Failed to reset metadata: $e'),
                        backgroundColor: Colors.red),
                  );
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

  void _showResetAllDialog(
      BuildContext context, WidgetRef ref, int translatedCount) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset All Translations'),
        content: Text(
            'Are you sure you want to reset all $translatedCount translated batches? This action cannot be undone.'),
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reset all translations')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Failed to reset: $e'),
                        backgroundColor: Colors.red),
                  );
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

  void _showResetBatchDialog(BuildContext context, WidgetRef ref,
      String batchLabel, List<int> chapterIndices, Set<int> translatedSet) {
    final translatedInBatch =
        chapterIndices.where(translatedSet.contains).toList();
    if (translatedInBatch.isEmpty) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Batch Translations'),
        content: Text(
            'Are you sure you want to reset ${translatedInBatch.length} translated chapters in "$batchLabel"? This action cannot be undone.'),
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
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text(
                            'Reset ${translatedInBatch.length} translations')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Failed to reset: $e'),
                        backgroundColor: Colors.red),
                  );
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

/// Helper class to represent a display item (batch or chapter)
class _DisplayItem {
  final bool isBatchLevel;
  final bool isMetadata;
  final String label;
  final TranslationBatch? batch;
  final List<TranslationBatch> batches;
  final List<int> chapterIndices;

  _DisplayItem({
    required this.isBatchLevel,
    this.isMetadata = false,
    required this.label,
    this.batch,
    this.batches = const [],
    required this.chapterIndices,
  });
}
