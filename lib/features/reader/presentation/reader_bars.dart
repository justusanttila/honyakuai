part of 'reader_view.dart';

/// Keeps a swipe that starts where the system's own gestures do from also
/// turning the page: the back gesture at the screen's sides, and at the
/// bottom the ones that go home, switch apps or bring up the navigation
/// bar. Strips over [child]'s edges take those drags, so only the system
/// acts on them. Taps still reach the page beneath.
class _SystemSwipeEdges extends StatelessWidget {
  const _SystemSwipeEdges({required this.child});

  final Widget child;

  /// How much of the screen's bottom is the system's.
  static double bottomOf(BuildContext context) {
    final bottom = MediaQuery.systemGestureInsetsOf(context).bottom;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS => math.max(bottom, _phoneBottom),
      _ => bottom,
    };
  }

  /// How much of the bottom belongs to the system at the least on a phone.
  /// The system may report nothing there while its navigation bar is
  /// hidden, as it is in the reader, and a thumb often lands a little above
  /// the edge.
  static const _phoneBottom = 48.0;

  /// The same for the voice's bar, which lies low on the screen and would be
  /// hard to take hold of above [bottomOf]. It is as high as Android's own
  /// swipes start, whatever the system reports.
  static double barBottomOf(BuildContext context) =>
      switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => 32,
        _ => MediaQuery.systemGestureInsetsOf(context).bottom,
      };

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.systemGestureInsetsOf(context);
    final bottom = bottomOf(context);
    // Always a stack, so the page view keeps its place when the insets
    // come or go.
    Widget strip() => GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) {},
    );
    return Stack(
      children: [
        Positioned.fill(child: child),
        if (insets.left > 0)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: insets.left,
            child: strip(),
          ),
        if (insets.right > 0)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: insets.right,
            child: strip(),
          ),
        if (bottom > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottom,
            child: strip(),
          ),
      ],
    );
  }
}

/// A strip at a side of the page that shows an arrow while the mouse is
/// over it; a click turns the page.
class _HoverArrow extends StatefulWidget {
  const _HoverArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  State<_HoverArrow> createState() => _HoverArrowState();
}

class _HoverArrowState extends State<_HoverArrow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          label: widget.tooltip,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: _hover ? 1 : 0,
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.bar,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.muted.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(widget.icon, color: colors.text, size: 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The buttons over the page, with the chapter's title between them. On a
/// phone they leave it no room, so there it has a line of its own below.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.colors,
    required this.onContents,
    required this.onSearch,
    required this.onSettings,
    required this.onClose,
    required this.bookmarked,
    required this.onBookmark,
    required this.onListen,
    required this.listening,
    required this.onLock,
  });

  final String title;
  final ReaderColors colors;
  final VoidCallback onContents;
  final VoidCallback onSearch;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  /// Whether the page shown is bookmarked, and what puts a bookmark on it
  /// or takes it off; null on a page with nothing to mark.
  final bool bookmarked;
  final VoidCallback? onBookmark;

  /// Gets the voice ready to read from this page, or stops it while it is on
  /// ([listening]); null where the book can't be read aloud.
  final VoidCallback? onListen;
  final bool listening;

  /// Turns touch off; null where there would be no way to turn pages then.
  final VoidCallback? onLock;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final name = _ChapterName(
      title: title,
      colors: colors,
      maxLines: narrow ? 2 : 1,
      onTap: onContents,
    );
    final buttons = SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.arrow_back),
            color: colors.muted,
            onPressed: onClose,
          ),
          Expanded(child: narrow ? const SizedBox.shrink() : name),
          IconButton(
            key: const Key('reader-bookmark'),
            tooltip: bookmarked ? 'Remove bookmark' : 'Bookmark this page',
            icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
            color: bookmarked ? colors.text : colors.muted,
            disabledColor: colors.muted.withValues(alpha: 0.3),
            onPressed: onBookmark,
          ),
          if (onListen != null)
            IconButton(
              key: const Key('reader-listen'),
              tooltip: listening ? 'Stop listening' : 'Listen from this page',
              icon: const Icon(Icons.headphones),
              style: listening
                  ? IconButton.styleFrom(backgroundColor: colors.spoken)
                  : null,
              color: listening ? colors.text : colors.muted,
              onPressed: onListen,
            ),
          if (onLock != null)
            IconButton(
              key: const Key('reader-lock'),
              tooltip: 'Lock touch',
              icon: const Icon(Icons.lock_outline),
              color: colors.muted,
              onPressed: onLock,
            ),
          IconButton(
            tooltip: 'Find in the book',
            icon: const Icon(Icons.search),
            color: colors.muted,
            onPressed: onSearch,
          ),
          IconButton(
            tooltip: 'Text and page settings',
            icon: const Icon(Icons.text_fields),
            color: colors.muted,
            onPressed: onSettings,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
    if (!narrow) return buttons;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        buttons,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: name,
        ),
      ],
    );
  }
}

/// The title of the chapter shown. Tapping it opens the Contents sheet.
class _ChapterName extends StatelessWidget {
  const _ChapterName({
    required this.title,
    required this.colors,
    required this.maxLines,
    required this.onTap,
  });

  final String title;
  final ReaderColors colors;
  final int maxLines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    heightFactor: 1,
    child: Tooltip(
      message: 'Contents',
      child: InkWell(
        key: const Key('reader-title-contents'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: colors.muted),
                ),
              ),
              Icon(Icons.arrow_drop_down, size: 20, color: colors.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.status,
    required this.colors,
    required this.onPrevious,
    required this.onNext,
    required this.runBar,
    this.scrubber,
  });

  /// The running translation's bar, under the page buttons.
  final Widget runBar;

  final String status;
  final ReaderColors colors;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  /// The page slider, shown above the page buttons.
  final Widget? scrubber;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: colors.muted);
    final buttons = SizedBox(
      height: 40,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous page',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left),
            color: colors.muted,
            onPressed: onPrevious,
          ),
          Expanded(
            child: Text(status, textAlign: TextAlign.center, style: style),
          ),
          IconButton(
            tooltip: 'Next page',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right),
            color: colors.muted,
            onPressed: onNext,
          ),
        ],
      ),
    );
    final scrubber = this.scrubber;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?scrubber, buttons, runBar],
    );
  }
}

/// A slider over the pages of the open chapter, with buttons to the start
/// of the previous and next chapters.
class _Scrubber extends StatelessWidget {
  const _Scrubber({
    required this.colors,
    required this.page,
    required this.pageCount,
    required this.onChanged,
    required this.onChangeEnd,
    required this.onPreviousChapter,
    required this.onNextChapter,
  });

  final ReaderColors colors;

  /// Zero-based.
  final double page;
  final int pageCount;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;

  @override
  Widget build(BuildContext context) {
    final last = math.max(pageCount - 1, 0).toDouble();
    final value = page.clamp(0.0, last);
    // No divisions: Flutter animates a discrete slider's thumb over
    // 75 ms divided by the share of the track it moves, so one page of a
    // 40 page chapter took three seconds and the thumb trailed page turns.
    // The pages are whole numbers anyway (the reader rounds them).
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous chapter',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.skip_previous),
            color: colors.muted,
            disabledColor: colors.muted.withValues(alpha: 0.3),
            onPressed: onPreviousChapter,
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: colors.text.withValues(alpha: 0.7),
                inactiveTrackColor: colors.muted.withValues(alpha: 0.3),
                thumbColor: colors.text,
                overlayColor: colors.text.withValues(alpha: 0.12),
                valueIndicatorColor: colors.text,
                valueIndicatorTextStyle: TextStyle(color: colors.background),
                showValueIndicator: ShowValueIndicator.onDrag,
                trackHeight: 3,
              ),
              child: Slider(
                value: value,
                max: last,
                label: 'Page ${value.round() + 1} of $pageCount',
                semanticFormatterCallback: (v) =>
                    'Page ${v.round() + 1} of $pageCount',
                onChanged: pageCount > 1 ? onChanged : null,
                onChangeEnd: pageCount > 1 ? onChangeEnd : null,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next chapter',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.skip_next),
            color: colors.muted,
            disabledColor: colors.muted.withValues(alpha: 0.3),
            onPressed: onNextChapter,
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, this.colors, {this.busy = false});
  final String text;
  final ReaderColors colors;

  /// Shows a spinner above the text.
  final bool busy;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            CircularProgressIndicator(color: colors.muted),
            const SizedBox(height: 16),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted),
          ),
        ],
      ),
    ),
  );
}

/// A spinner that shows only when the wait isn't over in a moment, as it
/// nearly always is.
class _LateSpinner extends StatelessWidget {
  const _LateSpinner(this.colors, {super.key});

  final ReaderColors colors;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 600),
    curve: const Interval(0.5, 1),
    builder: (context, shown, child) => shown == 0
        ? const SizedBox.expand()
        : Opacity(opacity: shown, child: child),
    child: Center(child: CircularProgressIndicator(color: colors.muted)),
  );
}
