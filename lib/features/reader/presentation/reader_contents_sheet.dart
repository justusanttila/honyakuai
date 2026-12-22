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
  final ValueChanged<int> onOpen;

  @override
  ConsumerState<_ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends ConsumerState<_ContentsSheet> {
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
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text('Contents', style: theme.textTheme.titleMedium),
        ),
        Expanded(
          child: SuperListView.builder(
            controller: _scroll,
            listController: _list,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            itemCount: rows.length,
            itemBuilder: (context, row) {
              final (i, missing) = rows[row];
              final chapter = book.chapters[i];
              final number =
                  (missing?.number ?? chapter.number ?? i + 1) + offset;
              final title = missing?.title ?? chapter.title;
              final current = i == widget.current && missing == null;
              final flags = chapter.blocks
                  .whereType<ReaderTextBlock>()
                  .where((b) => b.flagged)
                  .map((b) => b.ref)
                  .toSet()
                  .length;
              final color = current
                  ? scheme.onPrimaryContainer
                  : missing != null
                  ? theme.disabledColor
                  : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: ListTile(
                  key: ValueKey(
                    missing == null
                        ? 'reader-contents-$i'
                        : 'reader-missing-$number',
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
                      ? Text('Reading now', style: TextStyle(color: color))
                      : missing != null
                      ? Text('Not translated', style: TextStyle(color: color))
                      : null,
                  trailing: flags > 0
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
          ),
        ),
      ],
    );
  }
}
