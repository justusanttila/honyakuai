import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:epubx/epubx.dart';
import 'dart:io';
import 'dart:async';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../../../services/app_logger.dart';
// translatable_chapter is not used directly here
import '../../../translation/data/models/translation_batch.dart';

class BatchSelectionWidget extends HookWidget {
  final String epubPath;
  final ValueNotifier<Set<int>> selectedBatches;
  final ValueChanged<List<TranslationBatch>>? onBatchesLoaded;

  const BatchSelectionWidget({
    super.key,
    required this.epubPath,
    required this.selectedBatches,
    this.onBatchesLoaded,
  });

  @override
  Widget build(BuildContext context) {
    final batches = useState<List<TranslationBatch>>([]);
    final selectAll = useState<bool>(false);
    final isLoading = useState<bool>(true);
    final errorMessage = useState<String?>(null);

    Future<void> loadBatches() async {
      isLoading.value = true;
      errorMessage.value = null;
      try {
        final file = File(epubPath);
        final bytes = await file.readAsBytes();
        final book = await EpubReader.readBook(bytes).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException('EPUB parsing timed out'),
        );
        final pipeline = EpubPipelineRefactored(book: book);
        final extractedChapters = await pipeline.extractChapters().timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException('Chapter extraction timed out'),
        );

        AppLogger().d('EPUB parsing successful: found ${extractedChapters.length} chapters');
        AppLogger().d('EPUB spine items: ${book.Schema?.Package?.Spine?.Items?.length ?? 0}');
        AppLogger().d('EPUB HTML files: ${book.Content?.Html?.length ?? 0}');

        // Create intelligent batches
        final batchBuilder = pipeline.batchBuilder;
        final createdBatches = await batchBuilder.buildTranslationBatches(
          allPages: extractedChapters,
          maxBatchSizeBytes: 12000,
          minBatchSizeBytes: 2000,
          titleBatchSizeBytes: 3000,
        );

        AppLogger().d('Created ${createdBatches.length} batches');
        batches.value = createdBatches;
        onBatchesLoaded?.call(createdBatches);
      } catch (e) {
        AppLogger().e('Error loading batches: $e');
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
    
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Batch Selection',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  icon: Icon(selectAll.value ? Icons.deselect : Icons.select_all),
                  label: Text(selectAll.value ? 'Deselect All' : 'Select All'),
                  onPressed: () {
                    if (selectAll.value) {
                      selectedBatches.value = {};
                    } else {
                      selectedBatches.value = Set.from(
                        batches.value.map((batch) => batch.id),
                      );
                    }
                    selectAll.value = !selectAll.value;
                  },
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(batches.value.length, (index) {
                  final batch = batches.value[index];
                  final isSelected = selectedBatches.value.contains(batch.id);
                  
                  // Show batch type indicator
                  final typeIcon = batch.batchType == 'metadata' 
                    ? Icons.title 
                    : Icons.article;
                  
                  return FilterChip(
                    avatar: Icon(typeIcon, size: 16),
                    label: Text(batch.label),
                    selected: isSelected,
                    onSelected: (selected) {
                      final newSelection = Set<int>.from(selectedBatches.value);
                      if (selected) {
                        newSelection.add(batch.id);
                      } else {
                        newSelection.remove(batch.id);
                      }
                      selectedBatches.value = newSelection;
                      selectAll.value = newSelection.length == batches.value.length;
                    },
                  );
                }),
              )
            else
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.book, color: Colors.grey, size: 48),
                    const SizedBox(height: 8),
                    const Text(
                      'No chapters found',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
            Text(
              batches.value.isNotEmpty
                ? '${selectedBatches.value.length} of ${batches.value.length} batches selected'
                : 'No batches available',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
