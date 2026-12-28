part of 'reader_view.dart';

/// Selected words in one block of a chapter, in the block's own text, so
/// they are found again when the pages are laid out anew.
class _HeldRange {
  const _HeldRange(this.chapter, this.block, this.start, this.end, this.words);

  final String chapter;
  final int block;
  final int start;
  final int end;

  /// What it said there: after an edit the place may hold other words.
  final String words;
}

class _PageContent extends StatefulWidget {
  const _PageContent({
    this.registry,
    required this.chapter,
    required this.layout,
    required this.typography,
    required this.colors,
    required this.images,
    this.search,
    this.held = const [],
    this.spoken = const [],
    this.spokenWaits = false,
    this.onSelectionSettled,
    this.onSuggestedTitle,
  });

  final ReaderChapter chapter;
  final ReaderPageLayout layout;
  final ReaderTypography typography;
  final ReaderColors colors;
  final ReaderImageLoader images;

  /// The search whose matches the page marks, while one is open.
  final TextSearchController? search;

  /// The selected words the page marks itself, once its own selection is
  /// gone.
  final List<_HeldRange> held;

  /// The words being read aloud.
  final List<_HeldRange> spoken;

  /// Whether the voice waits at them instead of speaking.
  final bool spokenWaits;

  /// Told when a selection was made or changed and the finger is up.
  final VoidCallback? onSelectionSettled;

  /// Opens the title suggested for the chapter; null when there is none.
  final VoidCallback? onSuggestedTitle;

  /// Where the page puts itself, under its layout, while it is built.
  final Map<ReaderPageLayout, _PageContentState>? registry;

  @override
  State<_PageContent> createState() => _PageContentState();
}

class _PageContentState extends State<_PageContent> {
  /// One per text item of the page, by item index.
  final _notifiers = <int, SelectionListenerNotifier>{};

  @override
  void initState() {
    super.initState();
    widget.registry?[widget.layout] = this;
  }

  ValueListenable<SelectableRegionSelectionStatus>? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final status = SelectableRegionSelectionStatusScope.maybeOf(context);
    if (identical(status, _status)) return;
    _status?.removeListener(_statusChanged);
    _status = status?..addListener(_statusChanged);
  }

  void _statusChanged() {
    if (_status?.value == SelectableRegionSelectionStatus.finalized) {
      widget.onSelectionSettled?.call();
    }
  }

  @override
  void didUpdateWidget(_PageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout != widget.layout ||
        oldWidget.registry != widget.registry) {
      _leave(oldWidget);
      widget.registry?[widget.layout] = this;
    }
    if (oldWidget.layout != widget.layout) {
      // New items: new listeners. The old ones go once this frame has
      // moved the listeners over, as a listener may still reach its own.
      final old = _notifiers.values.toList();
      _notifiers.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final notifier in old) {
          notifier.dispose();
        }
      });
    }
  }

  @override
  void dispose() {
    _status?.removeListener(_statusChanged);
    _leave(widget);
    for (final notifier in _notifiers.values) {
      notifier.dispose();
    }
    super.dispose();
  }

  void _leave(_PageContent of) {
    // A page built anew for the same layout may have taken the place.
    if (identical(of.registry?[of.layout], this)) {
      of.registry!.remove(of.layout);
    }
  }

  /// The selected part of each text item, as (item index, start, end) in
  /// the item's own text, in page order.
  List<(int, int, int)> selectedRanges() {
    final result = <(int, int, int)>[];
    final indexes = _notifiers.keys.toList()..sort();
    for (final index in indexes) {
      final notifier = _notifiers[index]!;
      if (!notifier.registered) continue;
      final details = notifier.selection;
      final range = details.range;
      if (details.status != SelectionStatus.uncollapsed || range == null) {
        continue;
      }
      if (range.startOffset == range.endOffset) continue;
      result.add((index, range.startOffset, range.endOffset));
    }
    return result;
  }

  /// The marks of each text item, by item index.
  final _marks = <int, GlobalKey>{};

  /// Where the match the search is at lies, in [ancestor]'s coordinates, or
  /// null when it isn't on this page.
  Rect? currentMatchIn(RenderObject ancestor) {
    for (final key in _marks.values) {
      final render = key.currentContext?.findRenderObject();
      if (render is! _RenderMatchMarks || !render.hasSize) continue;
      final rect = render.currentRect;
      if (rect == null) continue;
      return MatrixUtils.transformRect(render.getTransformTo(ancestor), rect);
    }
    return null;
  }

  /// Where the words [ranges] on this page lie, in [ancestor]'s
  /// coordinates, or null when none of them are.
  Rect? rectOf(List<_HeldRange> ranges, RenderObject ancestor) {
    Rect? all;
    for (final MapEntry(key: index, value: key) in _marks.entries) {
      final item = widget.layout.items.elementAtOrNull(index);
      final render = key.currentContext?.findRenderObject();
      if (item is! TextSlice ||
          render is! _RenderMatchMarks ||
          !render.hasSize) {
        continue;
      }
      final part = _heldIn(ranges, item);
      final rect = part == null ? null : render.rectOf(part);
      if (rect == null) continue;
      final here = MatrixUtils.transformRect(
        render.getTransformTo(ancestor),
        rect,
      );
      all = all?.expandToInclude(here) ?? here;
    }
    return all;
  }

  /// The part of [item] that [ranges] cover, in the item's own text.
  (int, int)? _heldIn(List<_HeldRange> ranges, TextSlice item) {
    final block = widget.chapter.blocks[item.block];
    if (block is! ReaderTextBlock) return null;
    final text = block.text.plain;
    for (final range in ranges) {
      if (range.block != item.block || range.chapter != widget.chapter.key) {
        continue;
      }
      if (range.end > text.length ||
          text.substring(range.start, range.end) != range.words) {
        continue;
      }
      final start = math.max(range.start, item.start) - item.start;
      final end = math.min(range.end, item.end) - item.start;
      if (start < end) return (start, end);
    }
    return null;
  }

  /// The text on the page at [position], in global coordinates.
  ReaderTextBlock? textAt(Offset position) {
    for (final MapEntry(key: index, value: key) in _marks.entries) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      if (!(Offset.zero & box.size).contains(box.globalToLocal(position))) {
        continue;
      }
      final block = widget.chapter.blocks[widget.layout.items[index].block];
      if (block is ReaderTextBlock) return block;
    }
    return null;
  }

  /// What the search found in [item]. A paragraph can run over two pages,
  /// and so can a match: each page marks its own part.
  _PieceMatches? _matchesIn(TextSlice item, ReaderTextBlock block) {
    final search = widget.search;
    final pattern = search?.pattern;
    final id = (widget.chapter.key, item.block);
    if (search == null || pattern == null || !search.hasMatchesIn(id)) {
      return null;
    }
    final at = search.currentOrdinalIn(id);
    final ranges = <(int, int)>[];
    int? current;
    for (final (ordinal, match)
        in pattern.allMatches(block.text.plain).indexed) {
      if (match.end <= item.start || match.start >= item.end) continue;
      if (ordinal == at) current = ranges.length;
      ranges.add((
        math.max(match.start, item.start) - item.start,
        math.min(match.end, item.end) - item.start,
      ));
    }
    return ranges.isEmpty ? null : (ranges: ranges, current: current);
  }

  /// Whether what comes before item [index] on the page is the chapter's
  /// title.
  bool _followsTitle(int index) {
    if (index == 0) return false;
    final before = widget.chapter.blocks[widget.layout.items[index - 1].block];
    return before is ReaderTextBlock &&
        before.kind == TextBlockKind.chapterTitle;
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final chapter = widget.chapter;
    final typography = widget.typography;
    final colors = widget.colors;
    final images = widget.images;
    final children = <Widget>[];
    for (final (index, item) in layout.items.indexed) {
      if (item.gapBefore > 0) {
        final onSuggested = _followsTitle(index)
            ? widget.onSuggestedTitle
            : null;
        children.add(
          SizedBox(
            height: item.gapBefore,
            child: onSuggested == null
                ? null
                : _SuggestedTitleButton(colors: colors, onTap: onSuggested),
          ),
        );
      }
      final block = chapter.blocks[item.block];
      switch (item) {
        case TextSlice():
          final text = block as ReaderTextBlock;
          final widget = _MatchMarks(
            key: _marks.putIfAbsent(index, GlobalKey.new),
            matches: _matchesIn(item, text),
            held: _heldIn(this.widget.held, item),
            spoken: _heldIn(this.widget.spoken, item),
            spokenWaits: this.widget.spokenWaits,
            colors: colors,
            child: Text.rich(
              typography.span(text, text.text.slice(item.start, item.end)),
              textAlign: typography.alignFor(text),
              textScaler: typography.textScaler,
              textDirection: TextDirection.ltr,
            ),
          );
          // Keyed, so the listener keeps its place (and its one
          // registration) when the page around it changes.
          children.add(
            SelectionListener(
              key: ValueKey(('text', index)),
              selectionNotifier: _notifiers.putIfAbsent(
                index,
                SelectionListenerNotifier.new,
              ),
              child: text.flagged
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.flag,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: widget,
                    )
                  : widget,
            ),
          );
        case ImageSlot():
          final ref = (block as ReaderImageBlock).image;
          final image = images.peek(ref);
          children.add(
            Center(
              child: image == null
                  ? _PicturePlace(
                      size: item.size,
                      failed: images.isDone(ref),
                      colors: colors,
                    )
                  : Image.memory(
                      image.bytes,
                      width: item.size.width,
                      height: item.size.height,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
            ),
          );
      }
    }
    // Text measured by the paginator must break the same way here: give
    // it the same default style instead of the app's.
    return DefaultTextStyle(
      style: typography.body,
      child: Column(
        mainAxisAlignment: layout.centered
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Says under a chapter's title that a better one is suggested. It lies in
/// the space the page leaves there anyway, so the text stays where it is.
class _SuggestedTitleButton extends StatelessWidget {
  const _SuggestedTitleButton({required this.colors, required this.onTap});

  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SelectionContainer.disabled(
      child: Center(
        child: Semantics(
          button: true,
          child: GestureDetector(
            key: const Key('reader-suggested-title'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lightbulb_outline,
                      size: 16,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Suggested title',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a picture goes while it loads, or when it could not be loaded.
class _PicturePlace extends StatelessWidget {
  const _PicturePlace({
    required this.size,
    required this.failed,
    required this.colors,
  });

  final Size size;
  final bool failed;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: colors.muted, fontSize: 14, height: 1.3);
    return SizedBox.fromSize(
      size: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: colors.muted.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: failed
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image_outlined, color: colors.muted),
                        const SizedBox(width: 8),
                        Text('Picture could not be loaded', style: style),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colors.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text('Loading picture…', style: style),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
