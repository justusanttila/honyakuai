import 'package:material_ui/material_ui.dart';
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
import 'chapter_selection/chapter_run_marks.dart';
import 'chapter_selection/selection_actions_bar.dart';
import '../../../books/domain/book_details_service.dart';
import '../../../books/presentation/book_providers.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/web_novel_imports.dart';
import 'chapter_title_dialog.dart';
import 'syosetu_import_dialog.dart';
import '../../../../core/presentation/app_snack_bar.dart';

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

    // Chapters the running translation or the queue will get to.
    final runMarks = ref.watch(chapterRunMarksProvider(bookId));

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

    // Chapters that become queued or start translating can't stay chosen.
    final translatedSoFar = translatedChaptersAsync.value;
    final busyChapters = useMemoized(
      () => runMarks.busyChapters(batches.value, translatedSoFar ?? const {}),
      [runMarks, batches.value, translatedSoFar],
    );
    useEffect(() {
      final current = selectedChapters.value;
      if (busyChapters.isNotEmpty && current.any(busyChapters.contains)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          selectedChapters.value = selectedChapters.value.difference(
            busyChapters,
          );
        });
      }
      final metadataBatch = batches.value
          .where((batch) => batch.batchType == 'metadata')
          .firstOrNull;
      if (metadataBatch != null &&
          selectedMetadata.value &&
          runMarks.ofMetadata(metadataBatch, translated: false) != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          selectedMetadata.value = false;
        });
      }
      return null;
    }, [busyChapters, runMarks]);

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
    final pages = useMemoized(() => chapterListPages(displayItems), [
      displayItems,
    ]);
    final chosenPage = useState<int?>(null);
    final translatedNow = translatedChaptersAsync.value;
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
    // Chapter numbers on the rows: places in the list, from the site's
    // number for a web novel imported from a later chapter.
    final numberOffset = ref.watch(chapterNumberOffsetProvider(bookId));
    final rowNumbers = useMemoized(() => chapterNumbersOf(displayItems), [
      displayItems,
    ]);
    final pageNumbers = [
      for (final n
          in pages.length <= 1
              ? rowNumbers
              : rowNumbers.sublist(
                  pages[pageIndex].start,
                  pages[pageIndex].end,
                ))
        chapterNumberLabel(n, numberOffset),
    ];
    Widget pageBar() => _PageBar(
      pages: pages,
      items: displayItems,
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
                menu: _ChapterMenu(
                  bookId: bookId,
                  epubPath: epubPath,
                  translatedBatches:
                      translatedBatchesAsync.value ?? const {},
                ),
                actions: SelectionActionsBar(
                  extra: [_LoadNewChaptersButton(bookId, epubPath)],
                  onSelectRange: translatedNow == null || displayItems.isEmpty
                      ? null
                      : () async {
                          final range = await _askChapterRange(
                            context,
                            orderedChapterTitles(displayItems),
                            numberOffset,
                          );
                          if (range == null) return;
                          final from = range.from;
                          selectedChapters.value = untranslatedChaptersBetween(
                            displayItems,
                            translatedNow,
                            from,
                            range.to,
                          ).difference(busyChapters);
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
                              !translatedSet.contains(chapterIndex) &&
                              !busyChapters.contains(chapterIndex)) {
                            untranslatedIndices.add(chapterIndex);
                          }
                        }
                        selectedChapters.value = untranslatedIndices;

                        final metadataBatch = batches.value
                            .where((batch) => batch.batchType == 'metadata')
                            .firstOrNull;
                        if (metadataBatch != null &&
                            runMarks.ofMetadata(
                                  metadataBatch,
                                  translated: false,
                                ) ==
                                null &&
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
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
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
              if (pages.length > 1) SliverToBoxAdapter(child: pageBar()),
              translatedChaptersAsync.when(
                data: (translatedChapters) => translatedBatchesAsync.when(
                  data: (translatedBatches) => ChapterListView(
                    items: pageItems,
                    numbers: pageNumbers,
                    translatedChapters: translatedChapters,
                    translatedBatches: translatedBatches,
                    failedBatches: failedBatches,
                    runMarks: runMarks,
                    metadataStarted:
                        ref
                            .watch(hasTranslatedMetadataProvider(bookId))
                            .value ??
                        false,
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
              if (pages.length > 1) SliverToBoxAdapter(child: pageBar()),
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

/// Asks which chapters to select, from one to another (both included);
/// chapters outside are skipped (read elsewhere, say). [titles] are the
/// book's chapters in order; the user types the numbers the rows show,
/// which start after [offset]. Returns places counted from 1 in the list.
Future<({int from, int? to})?> _askChapterRange(
  BuildContext context,
  List<String> titles,
  int offset,
) {
  return showDialog<({int from, int? to})>(
    context: context,
    builder: (_) => _ChapterRangeDialog(titles: titles, offset: offset),
  );
}

class _ChapterRangeDialog extends StatefulWidget {
  const _ChapterRangeDialog({required this.titles, required this.offset});

  final List<String> titles;
  final int offset;

  @override
  State<_ChapterRangeDialog> createState() => _ChapterRangeDialogState();
}

class _ChapterRangeDialogState extends State<_ChapterRangeDialog> {
  final _from = TextEditingController();
  final _to = TextEditingController();

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  int get _count => widget.titles.length;
  int get _first => widget.offset + 1;
  int get _last => widget.offset + _count;

  /// A typed number as a place in the list (from 1); null when empty,
  /// [_bad] when not a chapter.
  int? _place(TextEditingController c) {
    final text = c.text.trim();
    if (text.isEmpty) return null;
    final n = int.tryParse(text);
    if (n == null || n < _first || n > _last) return _bad;
    return n - widget.offset;
  }

  static const _bad = -1;

  /// The chosen range, or null while it isn't one. An empty From starts
  /// at the first chapter, an empty To runs to the last.
  ({int from, int? to})? get _range {
    final from = _place(_from);
    final to = _place(_to);
    if (from == _bad || to == _bad) return null;
    if (from == null && to == null) return null;
    if (from != null && to != null && to < from) return null;
    return (from: from ?? 1, to: to);
  }

  String? get _problem {
    final from = _place(_from);
    final to = _place(_to);
    if (from == _bad || to == _bad) {
      return 'Chapters run from $_first to $_last.';
    }
    if (from != null && to != null && to < from) {
      return '“To” comes before “From”.';
    }
    return null;
  }

  void _submit() {
    final range = _range;
    if (range != null) Navigator.of(context).pop(range);
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint,
    Key key, {
    bool autofocus = false,
    TextInputAction? action,
  }) {
    return TextField(
      key: key,
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.number,
      textInputAction: action,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _submit(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final problem = _problem;
    final theme = Theme.of(context);
    // Titles can carry their own numbers that differ from the count (side
    // stories, prologues): show which chapters the numbers mean.
    final String detail;
    if (problem != null) {
      detail = problem;
    } else if (range == null) {
      detail = 'Leave “To” empty to go on to the last chapter.';
    } else {
      final to = range.to ?? _count;
      detail = to == range.from
          ? widget.titles[range.from - 1]
          : 'From: ${widget.titles[range.from - 1]}\nTo: ${widget.titles[to - 1]}';
    }
    return AlertDialog(
      title: const Text('Select chapters'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Selects the untranslated chapters in between '
            '($_first to $_last).',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _field(
                  _from,
                  'From',
                  '$_first',
                  const Key('select-range-from'),
                  autofocus: true,
                  action: TextInputAction.next,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _field(
                  _to,
                  'To',
                  '$_last',
                  const Key('select-range-to'),
                  action: TextInputAction.done,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            key: const Key('select-range-detail'),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: problem != null
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: range == null ? null : _submit,
          child: const Text('Select'),
        ),
      ],
    );
  }
}

/// "‹ Page 2 of 3 ▾ ›" over the titles the page runs from and to, with a
/// menu of every page. Pages are named by their titles, not by counting,
/// since titles often carry numbers of their own (side stories, a prologue).
class _PageBar extends StatelessWidget {
  const _PageBar({
    required this.pages,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  final List<ChapterListPage> pages;
  final List<ChapterSelectionDisplayItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  Widget _label(BuildContext context, int i, {required bool centered}) {
    final theme = Theme.of(context);
    final range = pageTitleRange(items, pages[i]);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          'Page ${i + 1} of ${pages.length}',
          style: theme.textTheme.labelLarge,
        ),
        if (range.isNotEmpty)
          Text(
            range,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: scheme.surfaceContainerHighest.withAlpha(140),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Previous chapters',
              visualDensity: VisualDensity.compact,
              onPressed: index > 0 ? () => onChanged(index - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: PopupMenuButton<int>(
                tooltip: 'Go to chapters',
                initialValue: index,
                onSelected: onChanged,
                itemBuilder: (context) => [
                  for (var i = 0; i < pages.length; i++)
                    PopupMenuItem(
                      value: i,
                      child: _label(context, i, centered: false),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(child: _label(context, index, centered: true)),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next chapters',
              visualDensity: VisualDensity.compact,
              onPressed: index < pages.length - 1
                  ? () => onChanged(index + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens Load more chapters for the web novel in [epubPath], or the
/// download of its chapters that is still going.
Future<void> _loadMore(
  BuildContext context,
  WidgetRef ref,
  String bookId,
  String? epubPath,
) {
  final loading = _loadingJob(ref.read(webNovelImportsProvider), bookId);
  if (loading != null) return showWebNovelImport(context, loading);
  final novel = ref.read(syosetuNovelOfBookProvider(epubPath)).value;
  if (novel == null) return Future.value();
  return showSyosetuImportDialog(
    context,
    initialInput: novel.toString(),
    bookTitle: ref.read(bookProvider(bookId)).value?.shownTitle,
  );
}

/// A download of [bookId]'s chapters that is still going.
WebNovelImport? _loadingJob(List<WebNovelImport> jobs, String bookId) =>
    jobs.where((j) => j.running && j.targetBookId == bookId).firstOrNull;

/// "Load 3 new chapters", shown when the site has chapters not loaded yet.
class _LoadNewChaptersButton extends ConsumerWidget {
  const _LoadNewChaptersButton(this.bookId, this.epubPath);

  final String bookId;
  final String epubPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final more = ref.watch(newChaptersOnSiteProvider(bookId));
    final novel = ref.watch(syosetuNovelOfBookProvider(epubPath)).value;
    final loading = ref.watch(
      webNovelImportsProvider.select((jobs) => _loadingJob(jobs, bookId)),
    );
    if (novel != null && loading != null) {
      return FilledButton.tonalIcon(
        key: const Key('loading-chapters'),
        style: SelectionActionsBar.buttonStyle,
        icon: const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: Text('Loading · ${loading.shortProgress}'),
        onPressed: () => showWebNovelImport(context, loading),
      );
    }
    if (more <= 0 || novel == null) return const SizedBox.shrink();
    return FilledButton.tonalIcon(
      key: const Key('load-new-chapters'),
      style: SelectionActionsBar.buttonStyle,
      icon: const Icon(Icons.download, size: 18),
      label: Text('Load $more new'),
      onPressed: () => _loadMore(context, ref, bookId, epubPath),
    );
  }
}

/// The ⋮ menu of the chapter list: load more chapters (web novels), queue
/// the untranslated ones, reset every translation.
class _ChapterMenu extends ConsumerWidget {
  const _ChapterMenu({
    required this.bookId,
    required this.epubPath,
    required this.translatedBatches,
  });

  final String bookId;
  final String epubPath;
  final Set<int> translatedBatches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novel = ref.watch(syosetuNovelOfBookProvider(epubPath)).value;
    final more = ref.watch(newChaptersOnSiteProvider(bookId));
    final counts = ref.watch(chapterCountsProvider).value?[bookId];
    final canQueue = counts != null && counts.translated < counts.stored;
    final loading = ref.watch(
      webNovelImportsProvider.select((jobs) => _loadingJob(jobs, bookId)),
    );
    final error = Theme.of(context).colorScheme.error;
    return PopupMenuButton<String>(
      key: const Key('chapter-selection-menu'),
      tooltip: 'More',
      icon: const Icon(Icons.more_vert),
      onSelected: (action) async {
        switch (action) {
          case 'load':
            await _loadMore(context, ref, bookId, epubPath);
          case 'queue':
            final snacks = Snacks.of(context);
            await ref
                .read(translationQueueProvider.notifier)
                .add(bookId: bookId);
            snacks.success('Queued the untranslated chapters.');
          case 'reset':
            ChapterSelectionResetDialogs.showResetAllDialog(
              context,
              ref,
              bookId,
              translatedBatches.length,
            );
        }
      },
      itemBuilder: (_) => [
        if (novel != null)
          PopupMenuItem(
            value: 'load',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.download),
              title: Text(
                loading != null
                    ? 'Loading chapters · ${loading.shortProgress}'
                    : more > 0
                    ? 'Load more chapters ($more new)'
                    : 'Load more chapters',
              ),
            ),
          ),
        PopupMenuItem(
          value: 'queue',
          enabled: canQueue,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.queue_outlined),
            title: Text('Queue untranslated chapters'),
          ),
        ),
        if (translatedBatches.isNotEmpty) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: 'reset',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_sweep, color: error),
              title: Text(
                'Reset all translations…',
                style: TextStyle(color: error),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The batches a list row stands for.
Set<int> _batchIdsOf(ChapterSelectionDisplayItem item) => {
  if (item.batch != null) item.batch!.id,
  for (final batch in item.batches) batch.id,
};
