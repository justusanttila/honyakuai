import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectionStatus;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../core/platform/volume_keys.dart';
import '../../books/presentation/book_navigation.dart';
import '../../books/presentation/book_providers.dart';
import '../../review/domain/added_paragraphs.dart';
import '../../review/presentation/review_providers.dart';
import '../../review/presentation/widgets/explain_sheet.dart';
import '../../translation/presentation/widgets/run_status_bar.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../data/reader_images.dart';
import '../data/reading_places.dart';
import '../domain/reader_document.dart';
import '../domain/reader_flags.dart';
import 'reader_paginator.dart';
import 'reader_providers.dart';
import 'reader_settings.dart';
import 'reader_settings_sheet.dart';
import 'reader_typography.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// Reads the translated book a page at a time, like an e-book reader, on a
/// screen of its own with the bars hidden until the middle is tapped.
///
/// Pages are laid out per chapter for the window and text settings, and
/// laid out again when either changes, keeping the place. Swiping or
/// tapping the edges turns pages (arrow keys and the mouse wheel on
/// desktop). Selected text can be explained by the model, flagged for
/// another translation look or opened in Review & edit.
class ReaderView extends ConsumerStatefulWidget {
  const ReaderView({super.key, required this.bookId});

  final String bookId;

  /// Opens the reader on its own screen.
  static Future<void> open(BuildContext context, String bookId) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen(bookId)));

  /// The reader's screen. The keyboard (for a flag's note, say) opens
  /// over the page rather than squeezing it: a smaller page would lay the
  /// chapter out again on every frame of the keyboard sliding in and out,
  /// and a flag saved meanwhile could lose the place.
  static Widget screen(String bookId) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: ReaderView(bookId: bookId),
  );

  @override
  ConsumerState<ReaderView> createState() => _ReaderViewState();
}

/// Where to land when a chapter is opened.
sealed class _Target {
  const _Target();
}

class _FirstPage extends _Target {
  const _FirstPage();
}

class _LastPage extends _Target {
  const _LastPage();
}

class _Anchor extends _Target {
  const _Anchor(this.block, this.offset, {this.keepSaved = false});
  final int block;
  final int offset;

  /// A place the reader returns to rather than one the reader moved to:
  /// the saved place on opening, or the place kept across a new layout or
  /// an edit. Landing on it does not save the place. Saving would store the
  /// start of the page holding it, which is earlier, so each reopening
  /// (with pages broken elsewhere, say after a rotation) would creep back.
  final bool keepSaved;

  _Anchor kept() => _Anchor(block, offset, keepSaved: true);
}

/// The narrowest reader that shows two pages side by side (in a window
/// wider than it is tall).
const twoPageMinWidth = 1000.0;

class _ReaderViewState extends ConsumerState<ReaderView> {
  ReaderBook? _book;
  int _chapter = -1;
  _Target? _target;
  PageController? _controller;
  int _generation = 0;
  Object? _layoutKey;

  /// The place a new layout keeps: the place the reader landed on, held
  /// until they turn a page. Each new layout (a font size slider dragged
  /// step by step, say) starts from it rather than from the start of the
  /// page it gave last time, which would lie earlier and creep back a page
  /// at a time.
  _Anchor? _layoutAnchor;
  Size _pageSize = Size.zero;

  /// How many pages show side by side: two on a wide window, as an open
  /// book, else one. Each item of the page view is a spread of this many
  /// pages, starting at an even page of the chapter.
  int _per = 1;

  /// How many spreads [pageCount] pages make.
  int _spreads(int pageCount) => (pageCount + _per - 1) ~/ _per;
  ReaderTypography? _typography;
  final _pages = <int, List<ReaderPageLayout>>{};
  final _loading = <int>{};

  /// Whether the bars show. They float over the page, so
  /// showing them never changes the page size or the pagination.
  bool _chrome = false;

  /// The insets the page keeps clear of. They are held while the bars
  /// show and for a moment after, so the phone's status bar coming and
  /// going with them never changes the page size or the pagination.
  EdgeInsets? _pagePadding;
  DateTime _chromeChangedAt = DateTime(0);
  final _focus = FocusNode(debugLabel: 'reader');

  /// The selected text and the page it is on.
  String? _selected;
  ReaderPageLayout? _selectedPage;

  /// The pages on screen, by layout, so a selection can be read back
  /// from where it lies on its page rather than matched by its words.
  final _pageContents = <ReaderPageLayout, _PageContentState>{};
  int _selectionGeneration = 0;
  DateTime _lastWheel = DateTime(0);

  /// The page the slider is held on while it is dragged. Pages turn as it
  /// moves, but the place is saved only once it is let go, so the other
  /// reader does not chase every page in between.
  double? _scrub;

  @override
  void initState() {
    super.initState();
    _places = ReadingPlaces(
      ref.read(databaseProvider),
      ref.read(sharedPreferencesProvider),
    );
    _setImmersive(true);
  }

  /// Where the reader's place goes for the other devices; the last one is
  /// written when the reader closes.
  late final ReadingPlaces _places;

  /// Whether the reader is the screen on top. Review or the Assistant
  /// opened from it go over it; the phone's bars come back while they
  /// show and go again on coming back.
  bool _onTop = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (onTop == _onTop) return;
    _onTop = onTop;
    if (onTop) {
      // The bars go away over the next frames; wait for them before the
      // page takes the insets again.
      _chromeChangedAt = DateTime.now();
      _setImmersive(true, statusBar: _chrome);
    } else {
      _setImmersive(false);
    }
  }

  @override
  void dispose() {
    unawaited(_places.flush(widget.bookId));
    _setImmersive(false);
    VolumeKeys.release(this);
    _controller?.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Full screen while reading. With the bars open the phone's status
  /// bar (clock, notifications) shows too; the navigation bar stays away.
  static void _setImmersive(bool on, {bool statusBar = false}) {
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return;
    }
    if (!on) {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    } else if (statusBar) {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: const [SystemUiOverlay.top],
      );
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  void _setChrome(bool on) {
    if (on == _chrome) return;
    setState(() {
      _chrome = on;
      _chromeChangedAt = DateTime.now();
    });
    _setImmersive(true, statusBar: on);
  }

  EdgeInsets _pageInsets(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final settled =
        DateTime.now().difference(_chromeChangedAt) >
        const Duration(milliseconds: 800);
    // Under another screen (Review opened from here) the phone's bars
    // show; the page keeps its insets so it comes back on the same page.
    if (_pagePadding == null || (_onTop && !_chrome && settled)) {
      _pagePadding = padding;
    }
    return _pagePadding!;
  }

  ReaderImageLoader get _images =>
      ref.read(readerImageLoaderProvider(widget.bookId));

  bool get _hasPrev => _chapter > 0;
  bool get _hasNext => _book != null && _chapter < _book!.chapters.length - 1;
  int get _lead => _hasPrev ? 1 : 0;

  // ── Pagination ──────────────────────────────────────────────────────────

  /// The pages of chapter [index], or null for a moment while its
  /// pictures load. A picture that takes longer gets a "Loading picture"
  /// place on its page, and the chapter is laid out again once it is in,
  /// so a slow or dead picture host never stops the reading.
  List<ReaderPageLayout>? _pagesFor(int index) {
    final book = _book;
    final typography = _typography;
    if (book == null || typography == null) return null;
    if (index < 0 || index >= book.chapters.length) return null;
    final cached = _pages[index];
    if (cached != null) return cached;

    final chapter = book.chapters[index];
    final images = _images;
    final pending = {
      for (final block in chapter.blocks)
        if (block is ReaderImageBlock && !images.isDone(block.image))
          block.image,
    };
    if (pending.isNotEmpty && _loading.add(index)) {
      _waited.remove(index);
      Timer(_pictureWait, () {
        if (!_loading.contains(index)) return;
        _waited.add(index);
        if (mounted) setState(() {});
      });
      Future.wait(pending.map(images.load)).whenComplete(() {
        _loading.remove(index);
        if (!mounted) return;
        setState(() => _picturesArrived(index));
      });
    }
    if (pending.isNotEmpty && !_waited.contains(index)) return null;
    final pages = ReaderPaginator(
      typography: typography,
      pageSize: _pageSize,
      imageSize: (ref) {
        final image = images.peek(ref);
        if (image != null) {
          return Size(image.width.toDouble(), image.height.toDouble());
        }
        // A place for the picture while it loads, a slim one if it failed.
        return images.isDone(ref) ? const Size(4, 1) : const Size(4, 3);
      },
    ).paginate(chapter);
    _pages[index] = pages;
    return pages;
  }

  /// How long a chapter waits for its pictures before it is laid out
  /// with places for them.
  static const _pictureWait = Duration(milliseconds: 800);

  /// Chapters laid out before their pictures were in.
  final _waited = <int>{};

  /// The pictures of chapter [index] are in: lays it out again with them,
  /// keeping the place when it is the open chapter.
  void _picturesArrived(int index) {
    if (!_waited.remove(index)) return;
    if (index == _chapter) {
      final anchor = _layoutAnchor ?? _currentAnchor;
      _pages.remove(index);
      _target ??= anchor?.kept();
    } else {
      _pages.remove(index);
    }
  }

  /// The page index shown now, within the chapter.
  int? get _currentPage {
    final controller = _controller;
    final pages = _pages[_chapter];
    if (controller == null || !controller.hasClients || pages == null) {
      return null;
    }
    final index = (controller.page ?? controller.initialPage.toDouble())
        .round();
    final spread = index - _lead;
    final page = spread * _per;
    if (spread < 0 || page >= pages.length) return null;
    return page;
  }

  /// The page the bars count: the page shown now, or while a neighbouring
  /// chapter's page is turned in, the nearest page of this chapter.
  int? get _shownPage {
    final controller = _controller;
    final pages = _pages[_chapter];
    if (controller == null || !controller.hasClients || pages == null) {
      return null;
    }
    final index = (controller.page ?? controller.initialPage.toDouble())
        .round();
    return ((index - _lead) * _per).clamp(0, pages.length - 1);
  }

  _Anchor? get _currentAnchor {
    final page = _currentPage;
    if (page == null) return null;
    final (block, offset) = _pages[_chapter]![page].anchor;
    return _Anchor(block, offset);
  }

  /// Lays out again from scratch, keeping the place.
  void _relayout() {
    final anchor = _layoutAnchor ?? _currentAnchor?.kept();
    _layoutAnchor = anchor;
    _pages.clear();
    _target ??= anchor;
  }

  void _openChapter(int index, _Target target) {
    setState(() {
      _chapter = index;
      _target = target;
      _clearSelection();
    });
  }

  /// Makes a controller for the current chapter once its pages are ready.
  void _resolveTarget(List<ReaderPageLayout> pages) {
    if (_controller != null && _target == null) return;
    final target = _target ?? const _FirstPage();
    final page = switch (target) {
      _FirstPage() => 0,
      _LastPage() => pages.length - 1,
      _Anchor(:final block, :final offset) => _pageOf(pages, block, offset),
    };
    final old = _controller;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _controller = PageController(initialPage: page ~/ _per + _lead);
    _generation++;
    _target = null;
    final save = !(target is _Anchor && target.keepSaved);
    _layoutAnchor = save ? null : target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (save) _savePosition();
      // The page count and number below the page are known now.
      setState(() {});
    });
  }

  static int _pageOf(List<ReaderPageLayout> pages, int block, int offset) {
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].contains(block, offset)) return i;
    }
    // Not shown as such (an edit changed it): the last page starting
    // before it.
    var best = 0;
    for (var i = 0; i < pages.length; i++) {
      final (b, o) = pages[i].anchor;
      if (b < block || (b == block && o <= offset)) best = i;
    }
    return best;
  }

  void _savePosition() {
    final book = _book;
    final anchor = _currentAnchor;
    if (!mounted || book == null || anchor == null) return;
    ref
        .read(readerPositionProvider(widget.bookId).notifier)
        .save(
          ReaderPosition(
            book.chapters[_chapter].key,
            anchor.block,
            anchor.offset,
          ),
        );
  }

  /// After a swipe settles: moves into the next or previous chapter when it
  /// landed on one of their pages, and saves the place.
  void _settled() {
    final controller = _controller;
    final pages = _pages[_chapter];
    // A chapter is about to open: this controller is on its way out.
    if (_target != null) return;
    if (controller == null || !controller.hasClients || pages == null) return;
    final index = controller.page!.round();
    if (_hasPrev && index == 0) {
      _openChapter(_chapter - 1, const _LastPage());
    } else if (_hasNext && index == _spreads(pages.length) + _lead) {
      _openChapter(_chapter + 1, const _FirstPage());
    } else {
      if (_scrub == null) _savePosition();
      setState(() {});
    }
  }

  /// Shows page [page] of this chapter while the slider is dragged.
  void _scrubTo(double page) {
    final controller = _controller;
    final pages = _pages[_chapter];
    if (controller == null || !controller.hasClients || pages == null) return;
    _clearSelection();
    final index = page.round().clamp(0, pages.length - 1);
    setState(() => _scrub = index.toDouble());
    final current = _currentPage;
    if (current == null || index ~/ _per != current ~/ _per) {
      controller.jumpToPage(index ~/ _per + _lead);
    }
  }

  void _endScrub(double page) {
    _scrubTo(page);
    setState(() => _scrub = null);
    _savePosition();
  }

  /// The reader holds the volume buttons while it is the screen on top
  /// and the setting is on; a sheet or another screen over it gives them
  /// back, so the volume works there.
  void _holdVolumeKeys(ReaderSettings settings) {
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (settings.volumeKeys && onTop) {
      final swapped = settings.volumeKeysSwapped;
      VolumeKeys.take(this, (direction) {
        if (!mounted) return;
        _turn(swapped ? -direction : direction);
      });
    } else {
      VolumeKeys.release(this);
    }
  }

  void _turn(int delta) {
    final controller = _controller;
    if (controller == null || !controller.hasClients) return;
    _clearSelection();
    final pages = _pages[_chapter];
    if (pages == null) return;
    final index = controller.page!.round();
    final target = index + delta;
    final last = _spreads(pages.length) - 1 + _lead + (_hasNext ? 1 : 0);
    if (target < 0 || target > last) return;
    controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  // ── Selection and flags ─────────────────────────────────────────────────

  void _clearSelection() {
    if (_selected == null) return;
    _selected = null;
    _selectedPage = null;
    _selectionGeneration++;
  }

  List<SelectedPassage> _selectedPassages() {
    final selected = _selected;
    final page = _selectedPage;
    final book = _book;
    if (selected == null || page == null || book == null) return const [];
    final chapter = book.chapters[_chapter];
    PageTextPiece piece(TextSlice item) {
      final block = chapter.blocks[item.block] as ReaderTextBlock;
      return PageTextPiece(
        block.ref,
        block.text.plain.substring(item.start, item.end),
      );
    }

    // Where the selection lies on the page tells its paragraphs apart even
    // when its words come up more than once there.
    final ranges = _pageContents[page]?.selectedRanges();
    if (ranges != null && ranges.isNotEmpty) {
      final passages = passagesForRanges([
        for (final (index, start, end) in ranges)
          if (page.items[index] case final TextSlice item)
            (piece(item), start, end),
      ]);
      if (passages.isNotEmpty) return passages;
    }
    return passagesForSelection([
      for (final item in page.items)
        if (item is TextSlice) piece(item),
    ], selected);
  }

  Set<ParagraphRef> get _flaggedOnChapter => {
    for (final block in _book!.chapters[_chapter].blocks)
      if (block is ReaderTextBlock && block.flagged && block.ref != null)
        block.ref!,
  };

  Future<void> _flagSelection() async {
    final passages = _selectedPassages();
    final snacks = Snacks.of(context);
    if (passages.isEmpty) {
      snacks.warning(
        'Select translated text to flag. Chapter titles and pictures '
        'cannot be flagged.',
      );
      return;
    }
    final flagged = _flaggedOnChapter;
    final allFlagged = passages.every((p) => flagged.contains(p.ref));
    final repository = ref.read(reviewRepositoryProvider);
    // Flagging a flagged passage again edits its flag: start from its note.
    String? note;
    for (final passage in passages) {
      if (!flagged.contains(passage.ref)) continue;
      try {
        note = await flagNoteOf(repository, widget.bookId, passage.ref);
      } catch (_) {}
      if (note != null) break;
    }
    if (!mounted) return;
    final result = await showDialog<_FlagResult>(
      context: context,
      builder: (context) => _FlagDialog(
        passages: passages,
        alreadyFlagged: allFlagged,
        initialNote: note ?? '',
      ),
    );
    if (result == null || !mounted) return;
    try {
      if (result.remove) {
        await clearFlags(repository, widget.bookId, passages.map((p) => p.ref));
      } else {
        await flagPassages(
          repository,
          widget.bookId,
          passages,
          note: result.note,
        );
      }
      setState(_clearSelection);
      snacks.success(
        result.remove
            ? 'Flag removed.'
            : allFlagged
            ? 'Flag updated.'
            : passages.length == 1
            ? 'Flagged ${passages.first.ref.alias}. It is listed on the Review tab.'
            : 'Flagged ${passages.length} paragraphs. They are listed on the Review tab.',
      );
    } catch (e) {
      snacks.error('Could not save the flag: $e');
    }
  }

  /// Adds the selected paragraphs to the assistant's next message.
  void _addSelectionToAssistant() {
    final passages = _selectedPassages();
    final snacks = Snacks.of(context);
    if (passages.isEmpty) {
      snacks.warning(
        'Select translated text to add. Chapter titles and pictures '
        'cannot be added.',
      );
      return;
    }
    final texts = <ParagraphRef, String>{
      for (final block in _book!.chapters[_chapter].blocks)
        if (block is ReaderTextBlock && block.ref != null)
          block.ref!: block.text.plain,
    };
    final notifier = ref.read(addedParagraphsProvider(widget.bookId).notifier);
    var list = notifier.state;
    var fresh = 0;
    for (final passage in passages) {
      final paragraph = AddedParagraph(
        batchIndex: passage.ref.batchIndex,
        number: passage.ref.number,
        preview: previewOf(texts[passage.ref], passage.quote),
      );
      if (list.contains(paragraph)) continue;
      list = [...list, paragraph];
      fresh++;
    }
    notifier.state = list;
    setState(_clearSelection);
    final bookId = widget.bookId;
    final navigatorContext = context;
    snacks.info(
      fresh == 0
          ? 'Already added to the assistant message.'
          : fresh == 1
          ? 'Added ${passages.first.ref.alias} to the assistant message.'
          : 'Added $fresh paragraphs to the assistant message.',
      // Goes by itself, even with its Open button.
      duration: const Duration(seconds: 3),
      actionLabel: 'Open',
      onAction: () {
        if (!navigatorContext.mounted) return;
        BookRoutes.openWork(navigatorContext, bookId, tab: 2);
      },
    );
  }

  /// Asks the model what the selected words mean or why they were
  /// translated so, with the passage around them and its Japanese.
  void _explainSelection() {
    final passages = _selectedPassages();
    final selected = _selected;
    final original = _book?.original ?? false;
    if (passages.isEmpty || selected == null) {
      Snacks.of(context).warning(
        'Select ${original ? 'some' : 'translated'} text to explain. '
        'Chapter titles and pictures cannot be explained.',
      );
      return;
    }
    // A selection over two batches is explained in the first.
    final batchIndex = passages.first.ref.batchIndex;
    final inBatch = [
      for (final p in passages)
        if (p.ref.batchIndex == batchIndex) p.ref.number,
    ];
    setState(_clearSelection);
    explainSelection(
      context,
      ref,
      bookId: widget.bookId,
      batchIndex: batchIndex,
      first: inBatch.reduce(math.min),
      last: inBatch.reduce(math.max),
      selection: selected,
      original: original,
    );
  }

  void _openInReview() {
    final passages = _selectedPassages();
    if (passages.isEmpty) return;
    final first = passages.first.ref;
    ref.read(selectedReviewBatchProvider(widget.bookId).notifier).state =
        first.batchIndex;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = first.alias;
    setState(_clearSelection);
    BookRoutes.openWork(context, widget.bookId, tab: 1);
  }

  // ── Sheets ──────────────────────────────────────────────────────────────

  void _showContents() {
    final book = _book;
    if (book == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.75,
        child: _ContentsSheet(
          bookId: widget.bookId,
          book: book,
          current: _chapter,
          onOpen: (index) {
            Navigator.pop(context);
            _openChapter(index, const _FirstPage());
          },
        ),
      ),
    );
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const ReaderSettingsSheet(),
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────

  void _takeBook(ReaderBook book) {
    if (identical(book, _book)) return;
    final previous = _book;
    // The place a new layout is holding wins over the start of the page
    // on screen, which lies before it.
    final anchor = _layoutAnchor ?? _currentAnchor;
    final key =
        previous != null && _chapter >= 0 && _chapter < previous.chapters.length
        ? previous.chapters[_chapter].key
        : null;
    _book = book;
    _pages.clear();
    if (book.isEmpty) {
      _chapter = -1;
      return;
    }
    if (key != null) {
      // The same book changed (an edit or a flag): stay in place.
      final index = book.indexOfKey(key);
      _chapter = index >= 0
          ? index
          : _chapter.clamp(0, book.chapters.length - 1);
      _target =
          _target ?? anchor?.kept() ?? _savedAnchor(key) ?? const _FirstPage();
      return;
    }
    final saved = ref.read(readerPositionProvider(widget.bookId));
    final index = saved == null ? -1 : book.indexOfKey(saved.chapterKey);
    if (index >= 0) {
      _chapter = index;
      _target = _Anchor(saved!.block, saved.offset, keepSaved: true);
    } else {
      _chapter = 0;
      _target = const _FirstPage();
    }
  }

  /// The saved place, when it is in chapter [key].
  _Anchor? _savedAnchor(String key) {
    final saved = ref.read(readerPositionProvider(widget.bookId));
    if (saved == null || saved.chapterKey != key) return null;
    return _Anchor(saved.block, saved.offset, keepSaved: true);
  }

  @override
  Widget build(BuildContext context) {
    final bookAsync = ref.watch(readerBookProvider(widget.bookId));
    // Held while the reader is open: unheard, the loader would be dropped
    // after every frame, forgetting the pictures it loaded, and a chapter
    // waiting for them would load them again and again.
    ref.watch(readerImageLoaderProvider(widget.bookId));
    final settings = ref.watch(readerSettingsProvider);
    _holdVolumeKeys(settings);
    final colors = ReaderColors.of(
      settings.theme,
      Theme.of(context).brightness,
    );

    final book = bookAsync.valueOrNull;
    Widget body;
    if (book == null) {
      body = SafeArea(
        child: bookAsync.hasError
            ? _Message('Could not open the book: ${bookAsync.error}', colors)
            : const Center(child: CircularProgressIndicator()),
      );
    } else {
      _takeBook(book);
      // The reader keeps the page inside the safe area itself, while its
      // bars reach out behind the status and navigation bars.
      body = book.isEmpty
          ? SafeArea(
              child: _Message(
                'Nothing is translated yet. Translate some chapters, then '
                'read them here.',
                colors,
              ),
            )
          : _reader(context, book, settings, colors);
    }

    return Theme(
      data: Theme.of(context).copyWith(
        brightness: colors.brightness,
        iconTheme: IconThemeData(color: colors.muted),
      ),
      // Status bar icons that read on the bar's shade.
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: colors.brightness,
          statusBarIconBrightness: colors.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: ColoredBox(color: colors.background, child: body),
      ),
    );
  }

  Widget _reader(
    BuildContext context,
    ReaderBook book,
    ReaderSettings settings,
    ReaderColors colors,
  ) {
    final chapter = book.chapters[_chapter];
    final textScaler = MediaQuery.textScalerOf(context);

    final pageArea = LayoutBuilder(
      builder: (context, constraints) {
        // A wide window shows two pages side by side, as an open book.
        final per =
            constraints.maxWidth >= twoPageMinWidth &&
                constraints.maxWidth > constraints.maxHeight * 1.2
            ? 2
            : 1;
        final pageWidth = constraints.maxWidth / per;
        // Long lines are tiring to read: on wide windows the text keeps
        // a book-like measure and the rest becomes margin.
        final measure = settings.fontSize * 38;
        final margin = math.max(
          settings.margin
              .clamp(ReaderSettings.minMargin, pageWidth / 4)
              .toDouble(),
          (pageWidth - measure) / 2,
        );
        final vertical = (settings.fontSize * 1.1).clamp(12.0, 40.0);
        final size = Size(
          (pageWidth - margin * 2).clamp(40.0, double.infinity),
          // A little room to spare against rounding in text layout.
          (constraints.maxHeight - vertical * 2 - 4).clamp(
            40.0,
            double.infinity,
          ),
        );
        final typography = ReaderTypography(settings, colors, textScaler);
        // Colours do not change the layout.
        final layoutKey = (
          size,
          settings.copyWith(theme: ReaderTheme.system),
          textScaler,
          per,
        );
        if (layoutKey != _layoutKey) {
          if (_layoutKey != null) _relayout();
          _layoutKey = layoutKey;
          _pageSize = size;
          _per = per;
        }
        _typography = typography;

        final pages = _pagesFor(_chapter);
        if (pages == null) {
          return _Message('Loading pictures…', colors, busy: true);
        }
        _resolveTarget(pages);
        // Get the neighbours ready, so turning into them is seamless.
        _pagesFor(_chapter - 1);
        _pagesFor(_chapter + 1);

        final count = _spreads(pages.length) + _lead + (_hasNext ? 1 : 0);
        final padding = EdgeInsets.symmetric(
          horizontal: margin,
          vertical: vertical,
        );
        return NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _settled());
            return false;
          },
          child: _BackSwipeEdges(
            child: PageView.builder(
              key: ValueKey(_generation),
              controller: _controller,
              itemCount: count,
              // Fires as soon as a turn passes the middle of the page, so the
              // page number and slider follow taps, swipes and the volume
              // buttons right away rather than after the turn settles.
              onPageChanged: (_) => setState(() {
                _layoutAnchor = null;
                _clearSelection();
              }),
              itemBuilder: (context, index) {
                if (_hasPrev && index == 0) {
                  final prev = _pages[_chapter - 1];
                  if (prev == null) return const SizedBox.shrink();
                  final start = (_spreads(prev.length) - 1) * _per;
                  return _spread(
                    book.chapters[_chapter - 1],
                    prev.sublist(start),
                    typography,
                    colors,
                    padding,
                    interactive: false,
                  );
                }
                if (_hasNext && index == count - 1) {
                  final next = _pages[_chapter + 1];
                  if (next == null) return const SizedBox.shrink();
                  return _spread(
                    book.chapters[_chapter + 1],
                    next.sublist(0, math.min(_per, next.length)),
                    typography,
                    colors,
                    padding,
                    interactive: false,
                  );
                }
                final start = (index - _lead) * _per;
                return _spread(
                  chapter,
                  pages.sublist(start, math.min(start + _per, pages.length)),
                  typography,
                  colors,
                  padding,
                );
              },
            ),
          ),
        );
      },
    );

    final page = _shownPage;
    final pages = _pages[_chapter];
    final status = pages == null
        ? ''
        : 'Chapter ${_chapter + 1} of ${book.chapters.length}'
              ' · ${_pagesLabel(page ?? 0, pages.length)}';

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.pageDown ||
            key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.arrowDown) {
          _turn(1);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.arrowUp) {
          _turn(-1);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.escape) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: _layout(
        colors: colors,
        topBar: _TopBar(
          title: chapter.title.isEmpty ? book.title : chapter.title,
          colors: colors,
          // A book read as is has no translation to flag.
          hasSelection: _selected != null && !book.original,
          onFlag: _flagSelection,
          onContents: _showContents,
          onSettings: _showSettings,
          onClose: () => Navigator.of(context).maybePop(),
        ),
        pageArea: Listener(
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent) return;
            GestureBinding.instance.pointerSignalResolver.register(event, (e) {
              final now = DateTime.now();
              if (now.difference(_lastWheel) <
                  const Duration(milliseconds: 250)) {
                return;
              }
              final dy = (e as PointerScrollEvent).scrollDelta.dy;
              final dx = e.scrollDelta.dx;
              final delta = dy.abs() >= dx.abs() ? dy : dx;
              if (delta == 0) return;
              _lastWheel = now;
              _turn(delta > 0 ? 1 : -1);
            });
          },
          child: pageArea,
        ),
        bottomBar: _BottomBar(
          // The running translation, as under every other page; here it
          // only shows with the bars, over the page.
          runBar: RunStatusBar(
            foreground: colors.text,
            muted: colors.muted,
            onOpen: (bookId) => BookRoutes.openWork(context, bookId),
          ),
          status: status,
          colors: colors,
          onPrevious: () => _turn(-1),
          onNext: () => _turn(1),
          scrubber: pages != null
              ? _Scrubber(
                  colors: colors,
                  page: _scrub ?? (page ?? 0).toDouble(),
                  pageCount: pages.length,
                  onChanged: _scrubTo,
                  onChangeEnd: _endScrub,
                  onPreviousChapter: _hasPrev
                      ? () => _openChapter(_chapter - 1, const _FirstPage())
                      : null,
                  onNextChapter: _hasNext
                      ? () => _openChapter(_chapter + 1, const _FirstPage())
                      : null,
                )
              : null,
        ),
      ),
    );
  }

  /// The page has the whole screen; the bars lie over it, shown and hidden
  /// by a tap in the middle, so they never move the text.
  Widget _layout({
    required ReaderColors colors,
    required Widget topBar,
    required Widget pageArea,
    required Widget bottomBar,
  }) {
    final edge = BorderSide(color: colors.muted.withValues(alpha: 0.35));
    Widget bar(Widget child, {required bool top}) => Material(
      color: colors.bar,
      elevation: 2,
      shadowColor: Colors.black54,
      shape: Border(
        bottom: top ? edge : BorderSide.none,
        top: top ? BorderSide.none : edge,
      ),
      // The shade runs up behind the status bar (or down behind the
      // navigation bar); the buttons stay clear of them.
      child: SafeArea(
        top: top,
        bottom: !top,
        child: Padding(
          padding: EdgeInsets.only(top: top ? 0 : 4, bottom: top ? 4 : 0),
          child: child,
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: _pageInsets(context),
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              removeTop: true,
              removeRight: true,
              removeBottom: true,
              child: pageArea,
            ),
          ),
        ),
        // A mouse turns pages with arrows that show at the sides as it
        // comes near them.
        if (_hoverArrows) ...[
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 64,
            child: _HoverArrow(
              key: const Key('reader-previous-arrow'),
              icon: Icons.chevron_left,
              tooltip: 'Previous page',
              colors: colors,
              onTap: () => _turn(-1),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 64,
            child: _HoverArrow(
              key: const Key('reader-next-arrow'),
              icon: Icons.chevron_right,
              tooltip: 'Next page',
              colors: colors,
              onTap: () => _turn(1),
            ),
          ),
        ],
        if (_chrome) ...[
          Positioned(top: 0, left: 0, right: 0, child: bar(topBar, top: true)),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: bar(bottomBar, top: false),
          ),
        ],
      ],
    );
  }

  /// Whether the page has arrows at its sides: on computers, which are
  /// read with a mouse, not on phones and tablets.
  static bool get _hoverArrows => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  /// "page 3 of 12", or "pages 3–4 of 12" for two side by side.
  String _pagesLabel(int page, int pageCount) {
    final last = math.min(page + _per, pageCount);
    return last - page > 1
        ? 'pages ${page + 1}–$last of $pageCount'
        : 'page ${page + 1} of $pageCount';
  }

  /// One item of the page view: a page, or on a wide window two side by
  /// side with a fold between them. A chapter's last spread may hold one.
  Widget _spread(
    ReaderChapter chapter,
    List<ReaderPageLayout> layouts,
    ReaderTypography typography,
    ReaderColors colors,
    EdgeInsets padding, {
    bool interactive = true,
  }) {
    if (_per == 1) {
      return _pageView(
        chapter,
        layouts.single,
        typography,
        colors,
        padding,
        interactive: interactive,
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _per; i++) ...[
          if (i > 0)
            Container(
              key: const Key('reader-fold'),
              width: 1,
              margin: EdgeInsets.symmetric(vertical: padding.top),
              color: colors.muted.withValues(alpha: 0.18),
            ),
          Expanded(
            child: i < layouts.length
                ? _pageView(
                    chapter,
                    layouts[i],
                    typography,
                    colors,
                    padding,
                    interactive: interactive,
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }

  Widget _pageView(
    ReaderChapter chapter,
    ReaderPageLayout layout,
    ReaderTypography typography,
    ReaderColors colors,
    EdgeInsets padding, {
    bool interactive = true,
  }) {
    final content = _PageContent(
      registry: interactive ? _pageContents : null,
      chapter: chapter,
      layout: layout,
      typography: typography,
      colors: colors,
      images: _images,
    );
    final page = Padding(
      padding: padding,
      child: ClipRect(child: content),
    );
    if (!interactive) return page;

    return SelectionArea(
      key: ValueKey(('selection', _selectionGeneration)),
      onSelectionChanged: (content) {
        final text = content?.plainText;
        final hasText = text != null && text.trim().isNotEmpty;
        final changed = (_selected != null) != hasText;
        _selected = hasText ? text : null;
        _selectedPage = hasText ? layout : null;
        // Rebuild only to show or hide the flag button.
        if (changed && mounted) setState(() {});
      },
      contextMenuBuilder: (context, state) {
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: state.contextMenuAnchors,
          // The reader's own actions first, so a phone's toolbar shows them
          // without opening its overflow menu.
          buttonItems: [
            ContextMenuButtonItem(
              label: 'Explain',
              onPressed: () {
                state.hideToolbar();
                _explainSelection();
              },
            ),
            // The original text of a book read as is can only be
            // explained: there is no translation to work on.
            if (!(_book?.original ?? false)) ...[
              ContextMenuButtonItem(
                label: 'Flag',
                onPressed: () {
                  state.hideToolbar();
                  _flagSelection();
                },
              ),
              ContextMenuButtonItem(
                label: 'Assistant',
                onPressed: () {
                  state.hideToolbar();
                  _addSelectionToAssistant();
                },
              ),
              ContextMenuButtonItem(
                label: 'Review',
                onPressed: () {
                  state.hideToolbar();
                  _openInReview();
                },
              ),
            ],
            ...state.contextMenuButtonItems,
          ],
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          if (_selected != null) {
            setState(_clearSelection);
            return;
          }
          // Measured across the whole reader, as one of two pages side by
          // side has only half of it.
          final box = context.findRenderObject() as RenderBox?;
          final width = box?.size.width ?? 0;
          final x =
              box?.globalToLocal(details.globalPosition).dx ??
              details.localPosition.dx;
          final touch = details.kind != PointerDeviceKind.mouse;
          if (touch && x < width * 0.3) {
            _turn(-1);
          } else if (touch && x > width * 0.7) {
            _turn(1);
          } else {
            _setChrome(!_chrome);
          }
        },
        child: page,
      ),
    );
  }
}

/// Keeps a swipe that starts where the system's back gesture does (the
/// screen's edges under Android's gesture navigation) from also turning
/// the page: strips over [child]'s sides take those drags, so the system
/// goes back on its own. Taps still reach the page beneath.
class _BackSwipeEdges extends StatelessWidget {
  const _BackSwipeEdges({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.systemGestureInsetsOf(context);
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

class _PageContent extends StatefulWidget {
  const _PageContent({
    this.registry,
    required this.chapter,
    required this.layout,
    required this.typography,
    required this.colors,
    required this.images,
  });

  final ReaderChapter chapter;
  final ReaderPageLayout layout;
  final ReaderTypography typography;
  final ReaderColors colors;
  final ReaderImageLoader images;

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

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final chapter = widget.chapter;
    final typography = widget.typography;
    final colors = widget.colors;
    final images = widget.images;
    final children = <Widget>[];
    for (final (index, item) in layout.items.indexed) {
      if (item.gapBefore > 0) children.add(SizedBox(height: item.gapBefore));
      final block = chapter.blocks[item.block];
      switch (item) {
        case TextSlice():
          final text = block as ReaderTextBlock;
          final widget = Text.rich(
            typography.span(text, text.text.slice(item.start, item.end)),
            textAlign: typography.alignFor(text),
            textScaler: typography.textScaler,
            textDirection: TextDirection.ltr,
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

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.colors,
    required this.hasSelection,
    required this.onFlag,
    required this.onContents,
    required this.onSettings,
    required this.onClose,
  });

  final String title;
  final ReaderColors colors;
  final bool hasSelection;
  final VoidCallback onFlag;
  final VoidCallback onContents;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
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
          // Tapping the chapter title opens the Contents sheet.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Tooltip(
                message: 'Contents',
                child: InkWell(
                  key: const Key('reader-title-contents'),
                  onTap: onContents,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          size: 20,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasSelection)
            TextButton.icon(
              onPressed: onFlag,
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: const Text('Flag'),
              style: TextButton.styleFrom(foregroundColor: colors.text),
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
  }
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
      final index = widget.current;
      if (index <= 0 || index >= _list.numberOfItems) return;
      _list.jumpToItem(index: index, scrollController: _scroll, alignment: 0.3);
    });
  }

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
        ref.watch(readerBookProvider(widget.bookId)).valueOrNull ?? widget.book;
    final offset = ref.watch(chapterNumberOffsetProvider(widget.bookId));
    final numberStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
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
            itemCount: book.chapters.length,
            itemBuilder: (context, i) {
              final chapter = book.chapters[i];
              final number = (chapter.number ?? i + 1) + offset;
              final current = i == widget.current;
              final flags = chapter.blocks
                  .whereType<ReaderTextBlock>()
                  .where((b) => b.flagged)
                  .map((b) => b.ref)
                  .toSet()
                  .length;
              final color = current ? scheme.onPrimaryContainer : null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: ListTile(
                  key: ValueKey('reader-contents-$i'),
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
                    chapter.title.isEmpty ? 'Chapter $number' : chapter.title,
                    style: current
                        ? const TextStyle(fontWeight: FontWeight.w700)
                        : null,
                  ),
                  subtitle: current
                      ? Text('Reading now', style: TextStyle(color: color))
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
        if (book.untranslatedChapters > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Text(
              '${book.untranslatedChapters} chapter'
              '${book.untranslatedChapters == 1 ? ' is' : 's are'} not '
              'translated yet and not shown.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _FlagResult {
  const _FlagResult({this.note = '', this.remove = false});
  final String note;
  final bool remove;
}

class _FlagDialog extends StatefulWidget {
  const _FlagDialog({
    required this.passages,
    required this.alreadyFlagged,
    this.initialNote = '',
  });

  final List<SelectedPassage> passages;
  final bool alreadyFlagged;

  /// The note of the flag being edited.
  final String initialNote;

  @override
  State<_FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<_FlagDialog> {
  late final _note = TextEditingController(text: widget.initialNote);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _FlagResult(note: _note.text));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
        widget.alreadyFlagged ? 'Edit flag' : 'Flag for retranslation',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final passage in widget.passages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${passage.ref.alias}  ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                        TextSpan(
                          text: '“${passage.quote}”',
                          style: const TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'What seems off? (optional)',
                  hintText: 'Wrong name, unclear, sounds unnatural…',
                  // Dim, so the example never reads as typed text.
                  hintStyle: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Flagged passages are marked on the Review tab, where the '
                'assistant can recheck them.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.alreadyFlagged)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _FlagResult(remove: true)),
            child: const Text('Remove flag'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.alreadyFlagged ? 'Save' : 'Flag'),
        ),
      ],
    );
  }
}
