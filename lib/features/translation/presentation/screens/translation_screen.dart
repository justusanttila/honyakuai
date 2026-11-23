import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../widgets/chapter_selection_widget.dart';
import '../widgets/context_meter.dart';
import '../widgets/cost_estimate_widget.dart';
import '../widgets/progress_indicator_widget.dart';
import '../widgets/action_buttons_widget.dart';
import '../widgets/run_status_bar.dart';
import '../widgets/web_novel_import_bar.dart';
import '../widgets/side_pane.dart';
import '../widgets/translation_queue_panel.dart';
import '../../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../data/models/translation_batch.dart' as models;
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../review/presentation/review_providers.dart';
import '../../../review/presentation/review_view.dart';
import '../../../review/presentation/widgets/editor_chat_panel.dart';
import '../../../projects/presentation/book_title_dialog.dart';
import 'package:path/path.dart' as p;

/// The open book's Translate and Review tabs, opened from its book page.
class TranslationScreen extends HookConsumerWidget {
  const TranslationScreen({super.key, this.initialTab = 0});

  /// 0 opens on Translate, 1 on Review, 2 on the assistant.
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedChapters = useState<Set<int>>({});
    final selectedMetadata = useState<bool>(false);
    final batches = useState<List<models.TranslationBatch>>([]);

    // Watch epubPath and reset selection when book changes
    final epubPath = ref.watch(epubPathProvider);
    final bookId = ref.watch(currentBookIdProvider);
    useEffect(() {
      selectedChapters.value = {};
      selectedMetadata.value = false;
      batches.value = [];
      return null;
    }, [epubPath]);

    // Group selected chapters back into batches for cost estimation
    final selectedBatchesList = useMemoized(() {
      return _groupChaptersByBatch(
        selectedChapters.value,
        batches.value,
        selectedMetadata.value,
      );
    }, [batches.value, selectedChapters.value, selectedMetadata.value]);

    final book = ref.watch(currentBookProvider).valueOrNull;
    final translatedTitle = book?.translatedTitle;
    final bookTitle = epubPath == null
        ? null
        : translatedTitle != null && translatedTitle.isNotEmpty
        ? translatedTitle
        : book?.title ?? p.basenameWithoutExtension(epubPath);

    final selection = epubPath != null && bookId != null
        ? BatchSelectionWidget(
            epubPath: epubPath,
            selectedChapters: selectedChapters,
            selectedMetadata: selectedMetadata,
            bookId: bookId,
            onBatchesLoaded: (loadedBatches) => batches.value = loadedBatches,
          )
        : null;

    // Everything about running a translation: what it costs, how it is
    // going, and the buttons.
    final hasSelection =
        selectedChapters.value.isNotEmpty || selectedMetadata.value;
    final runPanel = <Widget>[
      if (hasSelection) ...[
        CostEstimateWidget(selectedBatches: selectedBatchesList),
        const SizedBox(height: 12),
      ],
      const ProgressIndicatorWidget(bottomGap: 12),
      const TranslationQueueLine(),
      ActionButtonsWidget(
        selectedChapters: selectedChapters,
        selectedMetadata: selectedMetadata,
      ),
    ];

    /// The chapter list. It is a lazy sliver, so a long book does not
    /// build every row up front.
    Widget bookAndChapters(
      EdgeInsets padding, {
      required double gap,
      List<Widget> after = const [],
    }) {
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: padding,
            sliver: SliverMainAxisGroup(
              slivers: [
                if (selection != null)
                  // The margin a Card has.
                  SliverPadding(
                    padding: const EdgeInsets.all(4),
                    sliver: selection,
                  )
                else
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Open a book from the library first.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                if (after.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: gap),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: after,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    final translateTab = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1000) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: bookAndChapters(const EdgeInsets.all(16), gap: 16),
              ),
              SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: runPanel,
                  ),
                ),
              ),
            ],
          );
        }
        if (constraints.maxWidth < 600) {
          // Phone: the chapter list can be hundreds of rows long, so the
          // run panel stays pinned under it instead of at its end.
          return Column(
            children: [
              Expanded(
                child: bookAndChapters(const EdgeInsets.all(8), gap: 12),
              ),
              Material(
                elevation: 8,
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.5,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hasSelection)
                          CostEstimateWidget(
                            selectedBatches: selectedBatchesList,
                          ),
                        const ProgressIndicatorWidget(),
                        const SizedBox(height: 4),
                        const TranslationQueueLine(),
                        ActionButtonsWidget(
                          selectedChapters: selectedChapters,
                          selectedMetadata: selectedMetadata,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return bookAndChapters(
          const EdgeInsets.all(16),
          gap: 16,
          after: runPanel,
        );
      },
    );

    const noBook = Center(child: Text('Open a book from the library first.'));
    final views = <Widget>[
      translateTab,
      bookId == null ? noBook : ReviewView(bookId: bookId),
      bookId == null ? noBook : _AssistantTab(bookId: bookId),
    ];

    // Wide windows can show a second view beside the tabs.
    final width = MediaQuery.sizeOf(context).width;
    final canSplit = width >= sidePaneMinWidth;
    final sideView = canSplit ? ref.watch(sidePaneViewProvider) : null;

    // Wide windows put the tabs in the top bar, right after the title;
    // phones keep them in a row of their own that shares the width.
    final wideTabs = width >= 840;
    final Widget titleText = bookTitle == null
        ? const Text('HonyakuAI')
        : Tooltip(
            message: 'Show the full title',
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: book == null
                  ? null
                  : () => showBookTitleDialog(context, ref, book),
              child: Text(
                bookTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
    final tabBar = TabBar(
      isScrollable: wideTabs,
      tabAlignment: wideTabs ? TabAlignment.start : null,
      dividerHeight: wideTabs ? 0 : null,
      tabs: const [
        Tab(text: 'Translate'),
        Tab(text: 'Review'),
        Tab(text: 'Assistant'),
      ],
    );

    return DefaultTabController(
      length: views.length,
      initialIndex: initialTab.clamp(0, views.length - 1),
      child: _TabRequests(
        sideView: sideView,
        child: Scaffold(
          appBar: AppBar(
            title: wideTabs
                ? Row(
                    children: [
                      Flexible(child: titleText),
                      const SizedBox(width: 24),
                      Flexible(child: tabBar),
                    ],
                  )
                : titleText,
            actions: [
              if (bookId != null) BookContextMeterButton(bookId: bookId),
              if (canSplit) _SidePaneButton(open: sideView != null),
              IconButton(
                icon: const Icon(Icons.menu_book_outlined),
                tooltip: 'Glossary',
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => const GlossaryEditorDialog(),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined),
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
            bottom: wideTabs ? null : tabBar,
          ),
          // Phones draw the app under the system's navigation bar.
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                const WebNovelImportBar(),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: TabBarView(
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            // Each tab stays built while another shows, so
                            // switching back is instant.
                            for (final view in views) _KeepAlive(child: view),
                          ],
                        ),
                      ),
                      if (sideView != null) ...[
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: SidePane(view: sideView, views: views),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<models.TranslationBatch> _groupChaptersByBatch(
    Set<int> chapterIndices,
    List<models.TranslationBatch> allBatches,
    bool translateMetadata,
  ) {
    final result = <models.TranslationBatch>[];

    // First, add metadata batch if requested
    if (translateMetadata) {
      final metadataBatch = allBatches
          .where((batch) => batch.batchType == 'metadata')
          .firstOrNull;
      if (metadataBatch != null) {
        result.add(metadataBatch);
      }
    }

    // Then add content batches with selected chapters
    if (chapterIndices.isNotEmpty) {
      for (final batch in allBatches) {
        if (batch.batchType == 'metadata')
          continue; // Skip metadata, already handled
        final selectedChaptersInBatch = batch.chapters.where((ch) {
          final chapterIndex = _parseChapterIndex(ch.id);
          return chapterIndex != null && chapterIndices.contains(chapterIndex);
        }).toList();

        if (selectedChaptersInBatch.isNotEmpty) {
          // Create a new batch with only selected chapters
          result.add(
            models.TranslationBatch(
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
            ),
          );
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
      final match = RegExp(
        r'(?:ch_|front_|chapter_|page_)?(\d+)',
      ).firstMatch(cleanId);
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

/// Opens or closes the second pane on wide windows.
class _SidePaneButton extends ConsumerWidget {
  const _SidePaneButton({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: open ? 'Close side pane' : 'Side by side',
      isSelected: open,
      icon: const Icon(Icons.vertical_split_outlined),
      selectedIcon: const Icon(Icons.vertical_split),
      onPressed: () => ref
          .read(sidePaneViewProvider.notifier)
          .toggle(DefaultTabController.of(context).index),
    );
  }
}

/// Switches tabs when another part of the app asks to, such as the reader
/// opening a passage in Review & edit, and says when the Translate tab is
/// on screen, where the app's bottom run bar steps aside for its panel.
class _TabRequests extends HookConsumerWidget {
  const _TabRequests({required this.child, required this.sideView});

  final Widget child;

  /// The view in the side pane, or null when there is none.
  final int? sideView;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<int?>(mainTabRequestProvider, (_, tab) {
      if (tab == null) return;
      DefaultTabController.of(context).animateTo(tab);
      ref.read(mainTabRequestProvider.notifier).state = null;
    });
    final controller = DefaultTabController.of(context);
    final shown = ref.read(translatePanelShownProvider.notifier);
    useEffect(() {
      void update() {
        if (!context.mounted || !shown.mounted) return;
        shown.state = controller.index == 0 || sideView == 0;
      }

      // Not while building.
      Future.microtask(update);
      controller.addListener(update);
      return () {
        controller.removeListener(update);
        Future.microtask(() {
          if (shown.mounted) shown.state = false;
        });
      };
    }, [controller, sideView]);
    return child;
  }
}

/// The editing assistant as a tab of its own. Wide windows keep the
/// conversation to a readable width.
class _AssistantTab extends StatelessWidget {
  const _AssistantTab({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: EditorChatPanel(bookId: bookId),
      ),
    );
  }
}

/// Keeps a tab's page alive when it is scrolled out of the tab view.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
