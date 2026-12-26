part of 'reader_view.dart';

class _ContentsSheet extends ConsumerStatefulWidget {
  const _ContentsSheet({
    required this.bookId,
    required this.book,
    required this.current,
    required this.onOpen,
  });

  final String bookId;
  final ReaderBook book;
  final int current;

  /// Opens a chapter by its index, at [paragraph] of it when given.
  final void Function(int index, {int? paragraph}) onOpen;

  @override
  ConsumerState<_ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends ConsumerState<_ContentsSheet>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  final _scroll = ScrollController();
  final _list = ListController();

  @override
  void initState() {
    super.initState();
    // Opens on the chapter being read, a little below the top so the
    // chapters before it show too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.isAttached) return;
      final index = _rows(
        widget.book,
      ).indexWhere((row) => row.$1 == widget.current);
      if (index <= 0 || index >= _list.numberOfItems) return;
      _list.jumpToItem(index: index, scrollController: _scroll, alignment: 0.3);
    });
  }

  /// The rows: each chapter by its index in the book, and in the place of
  /// a page of missing chapters one for each of them.
  static List<(int, MissingChapter?)> _rows(ReaderBook book) => [
    for (final (i, chapter) in book.chapters.indexed)
      if (chapter.isMissing)
        for (final missing in chapter.missing) (i, missing)
      else
        (i, null),
  ];

  @override
  void dispose() {
    _tabs.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Follows the book, so an edited chapter title shows here at once.
    final book =
        ref.watch(readerBookProvider(widget.bookId)).value ?? widget.book;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Contents'),
            Tab(key: Key('reader-bookmarks-tab'), text: 'Bookmarks'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _contents(context),
              _Bookmarks(
                bookId: widget.bookId,
                book: book,
                onOpen: widget.onOpen,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _contents(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Follows the book, so an edited chapter title shows here at once.
    final book =
        ref.watch(readerBookProvider(widget.bookId)).value ?? widget.book;
    final offset = ref.watch(chapterNumberOffsetProvider(widget.bookId));
    final numberStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final rows = _rows(book);
    return SuperListView.builder(
      controller: _scroll,
      listController: _list,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      itemCount: rows.length,
      itemBuilder: (context, row) {
        final (i, missing) = rows[row];
        final chapter = book.chapters[i];
        final number = (missing?.number ?? chapter.number ?? i + 1) + offset;
        final title = missing?.title ?? chapter.title;
        final current = i == widget.current && missing == null;
        final flags = chapter.flags;
        final color = current
            ? scheme.onPrimaryContainer
            : missing != null
            ? theme.disabledColor
            : null;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: ListTile(
            key: ValueKey(
              missing == null ? 'reader-contents-$i' : 'reader-missing-$number',
            ),
            selected: current,
            selectedTileColor: scheme.primaryContainer,
            selectedColor: scheme.onPrimaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            horizontalTitleGap: 12,
            minLeadingWidth: 32,
            leading: SizedBox(
              width: 32,
              child: Text(
                '$number',
                textAlign: TextAlign.end,
                style: numberStyle?.copyWith(
                  color: color ?? scheme.onSurfaceVariant,
                  fontWeight: current ? FontWeight.w700 : null,
                ),
              ),
            ),
            title: Text(
              title.isEmpty ? 'Chapter $number' : title,
              style: TextStyle(
                color: missing == null ? null : color,
                fontWeight: current ? FontWeight.w700 : null,
              ),
            ),
            subtitle: current
                ? Text(
                    chapter.suggestedTitle == null
                        ? 'Reading now'
                        : 'Reading now · Suggested: '
                              '${chapter.suggestedTitle}',
                    style: TextStyle(color: color),
                  )
                : missing != null
                ? Text(
                    missing.downloading ? 'Downloading' : 'Not translated',
                    style: TextStyle(color: color),
                  )
                : chapter.suggestedTitle != null
                ? Text('Suggested: ${chapter.suggestedTitle}')
                : null,
            trailing: missing == null && chapter.suggestedTitle != null
                ? IconButton(
                    key: ValueKey('reader-suggested-title-$i'),
                    tooltip: 'Compare the titles',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.lightbulb_outline, size: 18),
                    onPressed: () => showSuggestedTitle(
                      context,
                      bookId: widget.bookId,
                      chapterIndex: chapter.number! - 1,
                    ),
                  )
                : flags > 0
                ? Tooltip(
                    message: '$flags flagged',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.flag_outlined, size: 16),
                        Text(' $flags'),
                      ],
                    ),
                  )
                : null,
            onTap: () => widget.onOpen(i),
          ),
        );
      },
    );
  }
}

/// The places marked in the book, each with its first words.
class _Bookmarks extends ConsumerWidget {
  const _Bookmarks({
    required this.bookId,
    required this.book,
    required this.onOpen,
  });

  final String bookId;
  final ReaderBook book;
  final void Function(int index, {int? paragraph}) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bookmarks = ref.watch(readerBookmarksProvider(bookId));
    final offset = ref.watch(chapterNumberOffsetProvider(bookId));
    if (bookmarks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No bookmarks yet. The bookmark button at the top of the page '
            'marks where you are.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      itemCount: bookmarks.length,
      itemBuilder: (context, i) {
        final bookmark = bookmarks[i];
        final chapter = book.chapters.elementAtOrNull(bookmark.chapter);
        final number = bookmark.number + offset;
        final title = chapter?.title ?? '';
        return ListTile(
          key: ValueKey('reader-bookmark-${bookmark.id}'),
          contentPadding: const EdgeInsets.only(left: 12, right: 4),
          title: Text(
            chapter?.isDownloading ?? false
                ? 'Downloading'
                : bookmark.isMissing
                ? 'Not translated'
                : bookmark.excerpt,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            title.isEmpty ? 'Chapter $number' : 'Chapter $number: $title',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'Remove bookmark',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => ref
                .read(databaseProvider)
                .bookmarksDao
                .removeBookmarks([bookmark.id]),
          ),
          onTap: () => onOpen(
            bookmark.chapter,
            paragraph: bookmark.isMissing ? null : bookmark.paragraph,
          ),
        );
      },
    );
  }
}
