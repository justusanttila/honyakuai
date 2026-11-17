import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../services/app_logger.dart';
import '../../../translation/data/models/translation_batch.dart';
import '../providers/chapter_status_provider.dart';
import '../providers/translation_state_provider.dart';
import 'chapter_selection/chapter_selection_display_utils.dart';
import 'chapter_selection/chapter_selection_reset_dialogs.dart';
import 'chapter_selection/chapter_selection_header.dart';
import 'chapter_selection/chapter_selection_loader.dart';
import 'chapter_selection/chapter_list_view.dart';
import 'chapter_selection/selection_actions_bar.dart';
import 'chapter_title_dialog.dart';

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
    final translatedChaptersAsync = ref.watch(
      translatedChaptersProvider(bookId),
    );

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
    // Whether the metadata batch's state has been seen since the batches
    // loaded, so a load that already had the titles does not reload.
    final metadataStateSeen = useRef<bool>(false);
    final reloadRef = useRef<Future<void> Function({bool quiet})?>(null);
    void reloadTitles() => reloadRef.value?.call(quiet: true);
    useEffect(() {
      translatedBatchesAsync.whenData((translatedBatchSet) {
        // Check if metadata batch is translated
        final metadataBatch = batches.value
            .where((batch) => batch.batchType == 'metadata')
            .firstOrNull;
        final isMetadataTranslated =
            metadataBatch != null &&
            translatedBatchSet.contains(metadataBatch.id);

        // Only deselect if metadata just became translated (not if it was already translated)
        if (isMetadataTranslated &&
            !previousMetadataTranslated.value &&
            selectedMetadata.value) {
          // Defer the update to avoid calling setState during build
          WidgetsBinding.instance.addPostFrameCallback((_) {
            selectedMetadata.value = false;
          });
        }

        // The translated chapter titles come with the metadata batch, and
        // the list shows titles read when it loaded: load it again so they
        // show without leaving the screen.
        if (metadataBatch != null &&
            metadataStateSeen.value &&
            isMetadataTranslated &&
            !previousMetadataTranslated.value) {
          WidgetsBinding.instance.addPostFrameCallback((_) => reloadTitles());
        }
        if (metadataBatch != null) metadataStateSeen.value = true;

        // Update previous state
        previousMetadataTranslated.value = isMetadataTranslated;
      });
      return null; // No cleanup needed
    }, [translatedBatchesAsync, batches.value]);

    /// Loads the batches; [quiet] keeps the list on screen while it does.
    Future<void> loadBatches({bool quiet = false}) async {
      if (!quiet) isLoading.value = true;
      errorMessage.value = null;
      try {
        final result = await loadChapterSelectionBatches(
          ref: ref,
          epubPath: epubPath,
          bookId: bookId,
        );

        batches.value = result.batches;
        errorMessage.value = result.errorMessage;
        onBatchesLoaded?.call(result.batches);
      } catch (e, st) {
        AppLogger().e(
          'Unhandled error while loading chapter selection batches',
          error: e,
          stackTrace: st,
        );
        batches.value = [];
        errorMessage.value = e.toString();
      } finally {
        isLoading.value = false;
      }
    }

    reloadRef.value = loadBatches;

    // Chapters added to the book (a Syosetu novel loaded in parts) show
    // without leaving the screen.
    final structureRevision = ref.watch(bookStructureRevisionProvider);
    final loadedRevision = useRef(structureRevision);

    useEffect(() {
      final quiet = loadedRevision.value != structureRevision;
      loadedRevision.value = structureRevision;
      loadBatches(quiet: quiet);
      return null;
    }, [epubPath, structureRevision]);

    final displayItems = useMemoized(
      () => groupItemsForDisplay(batches.value),
      [batches.value],
    );

    // Long books show 50 rows at a time. The list opens on the page with
    // the first untranslated chapter, and stays where the user moved it.
    final pages = useMemoized(
      () => chapterListPages(displayItems),
      [displayItems],
    );
    final chosenPage = useState<int?>(null);
    final translatedNow = translatedChaptersAsync.valueOrNull;
    final pageIndex = pages.isEmpty
        ? 0
        : (chosenPage.value ??
                  (translatedNow == null
                      ? 0
                      : firstUntranslatedPage(
                          pages,
                          displayItems,
                          translatedNow,
                        )))
              .clamp(0, pages.length - 1);
    final pageItems = pages.length <= 1
        ? displayItems
        : displayItems.sublist(pages[pageIndex].start, pages[pageIndex].end);
    Widget pageBar() => _PageBar(
      pages: pages,
      index: pageIndex,
      onChanged: (i) => chosenPage.value = i,
    );

    // Get all chapters across all batches
    final allChapters = useMemoized(() {
      return batches.value
          .expand(
            (batch) => batch.chapters.map((ch) => (batch: batch, chapter: ch)),
          )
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
      return batchChapterIndices.any(
        (index) => selectedChapters.value.contains(index),
      );
    }).length;

    // Rows are built only as they scroll into view: a web novel can have
    // a thousand chapters, and building them all made the tab pause.
    final theme = Theme.of(context);
    return DecoratedSliver(
      decoration: ShapeDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
        shape:
            theme.cardTheme.shape ??
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: ChapterSelectionHeader(
                actions: SelectionActionsBar(
                  resetAllAction: translatedBatchesAsync.maybeWhen(
                    data: (translatedBatches) => translatedBatches.isNotEmpty
                        ? TextButton.icon(
                            icon: const Icon(Icons.delete_sweep, size: 18),
                            label: const Text('Reset All'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.red,
                            ),
                            onPressed: () =>
                                ChapterSelectionResetDialogs.showResetAllDialog(
                                  context,
                                  ref,
                                  bookId,
                                  translatedBatches.length,
                                ),
                          )
                        : null,
                    orElse: () => null,
                  ),
                  onSelectFrom: translatedNow == null || displayItems.isEmpty
                      ? null
                      : () async {
                          final from = await _askStartChapter(
                            context,
                            displayItems,
                          );
                          if (from == null) return;
                          selectedChapters.value = untranslatedChaptersFrom(
                            displayItems,
                            translatedNow,
                            from,
                          );
                          // Show where the selection starts.
                          final at = pages.indexWhere(
                            (p) => from <= p.lastChapter,
                          );
                          chosenPage.value = at < 0 ? pages.length - 1 : at;
                        },
                  selectAll: selectAll.value,
                  onToggleSelectAll: () {
                    translatedChaptersAsync.whenData((translatedSet) {
                      if (selectAll.value) {
                        selectedChapters.value = {};
                        selectedMetadata.value = false;
                      } else {
                        final untranslatedIndices = <int>{};
                        for (final item in allChapters) {
                          final chapterIndex = parseChapterIndex(
                            item.chapter.id,
                          );
                          if (chapterIndex != null &&
                              !translatedSet.contains(chapterIndex)) {
                            untranslatedIndices.add(chapterIndex);
                          }
                        }
                        selectedChapters.value = untranslatedIndices;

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
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
            if (isLoading.value)
              const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (errorMessage.value != null)
              SliverToBoxAdapter(
                child: Center(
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
                ),
              )
            else if (batches.value.isNotEmpty) ...[
              if (pages.length > 1)
                SliverToBoxAdapter(child: pageBar()),
              translatedChaptersAsync.when(
                data: (translatedChapters) => translatedBatchesAsync.when(
                  data: (translatedBatches) => ChapterListView(
                    items: pageItems,
                    translatedChapters: translatedChapters,
                    translatedBatches: translatedBatches,
                    failedBatches: failedBatches,
                    selectedChapters: selectedChapters,
                    selectedMetadata: selectedMetadata,
                    onResetBatch: (item) {
                      ChapterSelectionResetDialogs.showResetBatchDialog(
                        context,
                        ref,
                        bookId,
                        item.label,
                        item.chapterIndices,
                        translatedChapters,
                        batchIds: _batchIdsOf(item),
                      );
                    },
                    onResetChapter: (item, chapterIndex) {
                      ChapterSelectionResetDialogs.showResetChapterDialog(
                        context,
                        ref,
                        bookId,
                        item.label,
                        chapterIndex,
                        batchIds: _batchIdsOf(item),
                      );
                    },
                    onEditTitle: (item) => editChapterTitles(
                      context,
                      bookId: bookId,
                      chapterIndices: item.chapterIndices,
                    ),
                    onResetMetadata: () {
                      ChapterSelectionResetDialogs.showResetMetadataDialog(
                        context,
                        ref,
                        bookId,
                      );
                    },
                  ),
                  loading: () => const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, stack) {
                    AppLogger().e(
                      'Error loading batch translation status: $err',
                    );
                    return SliverToBoxAdapter(
                      child: Text(
                        'Error loading batch translation status: $err',
                      ),
                    );
                  },
                ),
                loading: () => const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, stack) {
                  AppLogger().e('Error loading translation status: $err');
                  return SliverToBoxAdapter(
                    child: Text('Error loading translation status: $err'),
                  );
                },
              ),
              if (pages.length > 1)
                SliverToBoxAdapter(child: pageBar()),
            ] else
              SliverToBoxAdapter(
                child: Center(
                  child: Column(
                    children: [
                      const Icon(Icons.book, color: Colors.grey, size: 48),
                      const SizedBox(height: 8),
                      const Text(
                        'No chapters found',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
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
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            SliverToBoxAdapter(
              child: translatedChaptersAsync.when(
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
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks which chapter to start the selection at; chapters before it are
/// skipped (read elsewhere, say).
Future<int?> _askStartChapter(
  BuildContext context,
  List<ChapterSelectionDisplayItem> items,
) {
  final count = items
      .where((i) => !i.isMetadata)
      .fold<int>(0, (n, i) => n + i.chapterIndices.length);
  return showDialog<int>(
    context: context,
    builder: (_) => _StartChapterDialog(count: count),
  );
}

class _StartChapterDialog extends StatefulWidget {
  const _StartChapterDialog({required this.count});

  final int count;

  @override
  State<_StartChapterDialog> createState() => _StartChapterDialogState();
}

class _StartChapterDialogState extends State<_StartChapterDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _value {
    final n = int.tryParse(_controller.text.trim());
    return n == null || n < 1 || n > widget.count ? null : n;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select from chapter'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Selects every untranslated chapter from this one on, skipping '
            'the ones before it (1 to ${widget.count}).',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('select-from-chapter'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Chapter',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_value != null) Navigator.of(context).pop(_value);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _value == null
              ? null
              : () => Navigator.of(context).pop(_value),
          child: const Text('Select'),
        ),
      ],
    );
  }
}

/// "‹ Chapters 51–100 ›" with a menu of every page.
class _PageBar extends StatelessWidget {
  const _PageBar({
    required this.pages,
    required this.index,
    required this.onChanged,
  });

  final List<ChapterListPage> pages;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Previous chapters',
            onPressed: index > 0 ? () => onChanged(index - 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Flexible(
            child: PopupMenuButton<int>(
              tooltip: 'Go to chapters',
              initialValue: index,
              onSelected: onChanged,
              itemBuilder: (_) => [
                for (var i = 0; i < pages.length; i++)
                  PopupMenuItem(value: i, child: Text(pages[i].label)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${pages[index].label} · page ${index + 1} of '
                        '${pages.length}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next chapters',
            onPressed: index < pages.length - 1
                ? () => onChanged(index + 1)
                : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// The batches a list row stands for.
Set<int> _batchIdsOf(ChapterSelectionDisplayItem item) => {
  if (item.batch != null) item.batch!.id,
  for (final batch in item.batches) batch.id,
};
