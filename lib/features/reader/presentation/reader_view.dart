import 'dart:async';
import 'dart:math' as math;

import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderProxyBox, SelectionStatus;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../core/platform/volume_keys.dart';
import '../../account/account_providers.dart';
import '../../account/domain/library_sync.dart';
import '../../books/presentation/book_cover.dart';
import '../../books/presentation/book_navigation.dart';
import '../../listening/data/phone_player.dart';
import '../../listening/domain/book_listening.dart';
import '../../listening/domain/listening_text.dart';
import '../../listening/listening_beta.dart';
import '../../listening/listening_providers.dart';
import '../../listening/presentation/listening_bar.dart';
import '../../listening/presentation/listening_sheet.dart';
import '../../books/data/book_image_store.dart';
import '../../books/presentation/book_providers.dart';
import '../../review/domain/selected_place.dart';
import '../../review/presentation/review_providers.dart';
import '../../review/presentation/widgets/editor_chat_panel.dart'
    show assistantTabIndex;
import '../../review/presentation/widgets/passage_fix_dialog.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/providers/translation_state.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../../translation/presentation/widgets/chapter_title_dialog.dart';
import '../../translation/presentation/widgets/run_status_bar.dart';
import '../../../core/language/languages.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/utils/open_link.dart';
import '../../../services/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../data/reader_images.dart';
import '../data/reader_search_source.dart';
import '../data/reading_places.dart';
import '../domain/reader_bookmarks.dart';
import '../domain/reader_document.dart';
import '../domain/reader_flags.dart';
import 'book_search.dart';
import 'next_chapter.dart';
import 'page_turn.dart';
import 'selection_panel.dart';
import 'reader_paginator.dart';
import 'reader_providers.dart';
import 'reader_settings.dart';
import 'reader_settings_sheet.dart';
import 'reader_typography.dart';
import '../../../core/presentation/app_snack_bar.dart';

part 'reader_bars.dart';
part 'reader_page_content.dart';
part 'reader_contents_sheet.dart';
part 'reader_listening.dart';
part 'reader_missing_page.dart';
part 'reader_page_physics.dart';
part 'reader_search.dart';

/// Reads the translated book a page at a time, like an e-book reader, on a
/// screen of its own with the bars hidden until the middle is tapped.
///
/// Pages are laid out per chapter for the window and text settings, and
/// laid out again when either changes, keeping the place. Only the chapters
/// around the reader are loaded, however long the book is. Swiping or
/// tapping the edges turns pages (arrow keys and the mouse wheel on
/// desktop). A search finds words anywhere in the book. Selected text can
/// be asked about, edited in place, flagged for another look or opened in
/// Review & edit from a panel that comes up at the bottom.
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

/// The start of a paragraph, whose place in the chapter is known once its
/// text is.
class _Paragraph extends _Target {
  const _Paragraph(this.number);
  final int number;
}

/// The page already on screen, laid out in a new [_Span] window around it.
/// The reader did not move, so nothing is saved.
class _SamePage extends _Target {
  const _SamePage(this.block, this.offset);
  final int block;
  final int offset;
}

/// A chapter's place among the page view's items.
class _Span {
  const _Span(this.chapter, this.start, this.count, this.pages, this.text);

  final int chapter;

  /// Its first item, and how many it has.
  final int start;
  final int count;

  /// The pages as they were laid out when the span was made, or null for a
  /// chapter still waiting for its text or pictures, which has one empty
  /// item.
  final List<ReaderPageLayout>? pages;

  /// The chapter as it was when [pages] were made from it. It may have
  /// changed since, and the pages only fit this one.
  final ReaderChapter? text;

  int get end => start + count;
}

/// The narrowest reader that shows two pages side by side (in a window
/// wider than it is tall).
const twoPageMinWidth = 1000.0;

class _ReaderViewState extends ConsumerState<ReaderView>
    with SingleTickerProviderStateMixin, _Listening {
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

  /// The chapters the page view holds: the one that was open when it was
  /// made, with whole chapters before and after it. Turning over a chapter
  /// border is then a page turn like any other, and the reader can swipe
  /// on (or back) before it has settled. Once nothing moves, a new window
  /// is made around the chapter then open ([_moveWindow]).
  List<_Span> _window = const [];

  /// The chapter [_window] was made around.
  int _windowCenter = -1;

  /// Fingers on the page now; the window waits for them, since a page
  /// view made anew would drop the swipe they are making.
  int _fingers = 0;

  /// Whether the reader turned a page since the place was last saved.
  bool _turned = false;

  /// Whether a page is being turned, or its place still has to be saved.
  /// Whatever reaches the book meanwhile (the next chapter starting to load,
  /// arriving or being translated, more of this one's text) waits until the
  /// page lies still: laying out again replaces the page view, and the page
  /// would jump to its place in the middle of the turn.
  bool get _turning {
    final controller = _controller;
    if (_target != null || controller == null || !controller.hasClients) {
      return false;
    }
    return _turned ||
        _fingers > 0 ||
        _scrub != null ||
        controller.position.isScrollingNotifier.value;
  }

  /// The chapters, by key, to lay out again once no page is being turned.
  final _stale = <String>{};

  /// How many spreads [pageCount] pages make.
  int _spreads(int pageCount) => (pageCount + _per - 1) ~/ _per;
  ReaderTypography? _typography;
  final _pages = <int, List<ReaderPageLayout>>{};

  /// The chapters around the reader with their text, by their keys, and
  /// what follows each in the database. The rest of the book isn't loaded.
  final _texts = <String, ReaderChapter>{};
  final _following =
      <String, ProviderSubscription<AsyncValue<ReaderChapter>>>{};

  /// Why the text of a chapter could not be read.
  final _failed = <String, Object>{};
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

  /// Whether touch is locked: nothing on the page answers a finger, the
  /// volume buttons turn the pages, and going back unlocks it.
  bool _locked = false;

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

  /// Finds words in the whole book; its bar takes the place of the others
  /// while it is open.
  late final _search = BookSearch(
    book: () => _book,
    place: _searchPlace,
    count: (chapters, query) => ReaderSearchSource(
      ref.read(databaseProvider),
    ).count(chapters, query, original: _book?.original ?? false),
    load: _textForSearch,
    show: _showMatch,
  )..addListener(_searchChanged);
  final _searchFocus = FocusNode(debugLabel: 'reader search');
  bool _searching = false;

  /// How far the page is moved up so that the match the search is at, or the
  /// selected text, isn't under the bar at the bottom or the keyboard, or as
  /// far as the reader scrolled it.
  late final _lift = AnimationController.unbounded(vsync: this);

  /// Where [_lift] is or is going.
  double _liftGoal = 0;

  /// Whether the reader scrolled the page while something covers part of it:
  /// then it stays where they left it.
  bool _scrolled = false;
  final _pageAreaKey = GlobalKey();

  /// What the panel at the bottom is about: the selection as it was when
  /// the finger was last lifted, and where it lies.
  PanelSelection? _picked;
  List<_HeldRange> _pickedRanges = const [];

  /// Whether the page marks [_picked] itself. Its own selection goes when
  /// the panel takes the focus or the pages are laid out again.
  bool _held = false;

  /// Whether the panel has grown over the page.
  bool _panelExpanded = false;

  /// Whether the panel is sliding away, with the page coming down beside it.
  bool _panelLeaving = false;
  final _panelKey = GlobalKey<SelectionPanelState>();
  final _panelBoxKey = GlobalKey();
  final _panelFocus = FocusNode(debugLabel: 'reader selection panel');
  final _searchBarKey = GlobalKey();
  final _topBarKey = GlobalKey();
  final _bottomBarKey = GlobalKey();

  /// What [_liftForVoice] last went by.
  Object? _voiceLift;

  @override
  void initState() {
    super.initState();
    _places = ReadingPlaces(
      ref.read(databaseProvider),
      ref.read(sharedPreferencesProvider),
    );
    _setImmersive(true);
    // Once the first frame is through: no provider may change during it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(nextChaptersProvider.notifier).readerOpened(widget.bookId);
      setState(() => _readerOpened = true);
    });
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final hidden =
            state != AppLifecycleState.resumed &&
            state != AppLifecycleState.inactive;
        if (hidden == _hidden) return;
        _hidden = hidden;
        if (hidden) {
          unawaited(_places.flush(widget.bookId));
          _listeningHidden();
        } else {
          _listeningShown();
        }
      },
    );
  }

  /// Where the reader's place goes for the other devices; the last one is
  /// written when the reader closes, or the app goes out of view: a phone
  /// may end it there without another word.
  late final ReadingPlaces _places;
  late final AppLifecycleListener _lifecycle;

  /// Whether the app is out of view, as with the screen off. No page is
  /// drawn or turned then.
  bool _hidden = false;

  /// Whether [NextChapters] knows of this reader.
  bool _readerOpened = false;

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
    _lifecycle.dispose();
    unawaited(_places.flush(widget.bookId));
    _setImmersive(false);
    _endListening();
    VolumeKeys.release(this);
    _controller?.dispose();
    _lift.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _panelFocus.dispose();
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

  /// Locks touch, with only the page left on screen.
  void _lock() {
    _setChrome(false);
    setState(() {
      _clearSelection();
      _locked = true;
    });
    // From the page, so the notice is as light or dark as the reader.
    Snacks.of(_pageAreaKey.currentContext ?? context).info(
      _listening?.isOn ?? false
          ? 'Touch is locked. Go back to unlock.'
          : 'Touch is locked. The volume buttons turn pages; go back to unlock.',
    );
  }

  void _unlock() {
    setState(() => _locked = false);
    Snacks.of(
      _pageAreaKey.currentContext ?? context,
    ).info('Touch is unlocked.', duration: const Duration(seconds: 2));
  }

  EdgeInsets _pageInsets(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final settled =
        DateTime.now().difference(_chromeChangedAt) >
        const Duration(milliseconds: 800);
    // Under another screen (Review opened from here) the phone's bars
    // show; the page keeps its insets so it comes back on the same page.
    // The keyboard of a search or of a question about the selection takes
    // the bottom inset away; the page keeps that too.
    if (_pagePadding == null ||
        (_onTop && !_chrome && !_searching && _picked == null && settled)) {
      _pagePadding = padding;
    }
    return _pagePadding!;
  }

  ReaderImageLoader get _images =>
      ref.read(readerImageLoaderProvider(widget.bookId));

  bool get _hasPrev => _chapter > 0;
  bool get _hasNext => _book != null && _chapter < _book!.chapters.length - 1;

  // ── Chapters ────────────────────────────────────────────────────────────

  /// Chapter [index] with its text, or null while it loads. From then on its
  /// changes come by themselves ([_textArrived]) until the reader is far
  /// away from it.
  ReaderChapter? _textOf(int index) {
    final listed = _book!.chapters[index];
    if (listed.isMissing) return listed;
    final key = listed.key;
    if (!_following.containsKey(key)) {
      final following = ref.listenManual(
        _chapterProvider(listed),
        (_, next) => _textArrived(key, next),
      );
      _following[key] = following;
      // Another reader or the search may have it already.
      if (following.read().value case final text?) _texts[key] = text;
    }
    return _texts[key];
  }

  StreamProvider<ReaderChapter> _chapterProvider(ReaderChapter listed) =>
      readerChapterProvider((
        bookId: widget.bookId,
        chapterId: chapterIdOfKey(listed.key)!,
      ));

  /// The text of the chapter named [key] is in, or something of it changed.
  /// Only its own pages are laid out again.
  void _textArrived(String key, AsyncValue<ReaderChapter> next) {
    if (!mounted) return;
    final text = next.value;
    if (text == null) {
      if (next.error case final error?) setState(() => _failed[key] = error);
      return;
    }
    final old = _texts[key];
    if (identical(text, old)) return;
    setState(() {
      _failed.remove(key);
      _texts[key] = text;
      if (old == null) return;
      final index = _book?.indexOfKey(key) ?? -1;
      if (index >= 0) _layAgain(index);
      if (_searching) _search.setTexts();
    });
  }

  /// Drops the pages of chapter [index], to be laid out again as it is now,
  /// once no page is being turned. The open chapter keeps its place.
  void _layAgain(int index) {
    if (_turning) {
      _stale.add(_book!.chapters[index].key);
      return;
    }
    if (index == _chapter) {
      _holdSelection();
      // The place a new layout is holding wins over the start of the page
      // on screen, which lies before it.
      _target ??= (_layoutAnchor ?? _currentAnchor)?.kept();
    }
    _pages.remove(index);
  }

  /// Lays out again the chapters that waited for a page turn.
  void _layStaleAgain() {
    if (_stale.isEmpty || _turning) return;
    final keys = _stale.toList();
    _stale.clear();
    for (final key in keys) {
      final index = _book?.indexOfKey(key) ?? -1;
      if (index >= 0) _layAgain(index);
    }
  }

  /// How many chapters are kept on each side of those in the page view.
  static const _keptAround = 2;

  /// Lets go of the text and pages of chapters the reader has left behind.
  void _dropFarChapters() {
    final book = _book;
    if (!mounted || book == null || _chapter < 0) return;
    var first = _chapter;
    var last = _chapter;
    for (final span in _window) {
      first = math.min(first, span.chapter);
      last = math.max(last, span.chapter);
    }
    first -= _keptAround;
    last += _keptAround;
    final kept = {
      for (var i = math.max(0, first); i <= last; i++)
        ?book.chapters.elementAtOrNull(i)?.key,
    };
    _pages.removeWhere((index, _) => index < first || index > last);
    for (final key in _following.keys.toList()) {
      if (kept.contains(key)) continue;
      _following.remove(key)!.close();
      _texts.remove(key);
      _failed.remove(key);
    }
  }

  /// The open chapter with its text, once that is in.
  ReaderChapter? get _open => _book == null || _chapter < 0
      ? null
      : _texts[_book!.chapters[_chapter].key];

  // ── Pagination ──────────────────────────────────────────────────────────

  /// The pages of chapter [index], or null for a moment while its text and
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

    final chapter = _textOf(index);
    if (chapter == null) return null;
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
    if (_waited.remove(index)) _layAgain(index);
  }

  /// The span and page index shown now, or null while nothing is laid out.
  (_Span, int)? get _shown {
    final controller = _controller;
    if (controller == null || !controller.hasClients) return null;
    final index = (controller.page ?? controller.initialPage.toDouble())
        .round();
    for (final span in _window) {
      if (index >= span.start && index < span.end) {
        return (span, (index - span.start) * _per);
      }
    }
    return null;
  }

  /// The open chapter's place in the page view.
  _Span? get _span =>
      _window.where((span) => span.chapter == _chapter).firstOrNull;

  /// The page index shown now, within the chapter.
  int? get _currentPage {
    final shown = _shown;
    if (shown == null) return null;
    final (span, page) = shown;
    return span.chapter == _chapter && span.pages != null ? page : null;
  }

  /// The page the bars count: the page shown now, or while a neighbouring
  /// chapter's page is turned in, the nearest page of this chapter.
  int? get _shownPage {
    final pages = _pages[_chapter];
    final shown = _shown;
    if (pages == null || shown == null) return null;
    final (span, page) = shown;
    if (span.chapter < _chapter) return 0;
    if (span.chapter > _chapter) return pages.length - 1;
    return page.clamp(0, pages.length - 1);
  }

  _Anchor? get _currentAnchor {
    final page = _currentPage;
    if (page == null) return null;
    final (block, offset) = _span!.pages![page].anchor;
    return _Anchor(block, offset);
  }

  /// Lays out again from scratch, keeping the place.
  void _relayout() {
    _holdSelection();
    final anchor = _layoutAnchor ?? _currentAnchor?.kept();
    _layoutAnchor = anchor;
    _pages.clear();
    _target ??=
        anchor ??
        _savedAnchor(_book!.chapters[_chapter].key) ??
        const _FirstPage();
  }

  @override
  void _openChapter(int index, _Target target, {bool byVoice = false}) {
    if (!byVoice) _turnedByHand();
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
      _Anchor(:final block, :final offset) ||
      _SamePage(:final block, :final offset) => _pageOf(pages, block, offset),
      _Paragraph(:final number) => _pageOf(
        pages,
        _open?.blockOf(number) ?? 0,
        0,
      ),
    };
    final old = _controller;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _window = _windowAround(pages);
    _windowCenter = _chapter;
    _controller = PageController(initialPage: page ~/ _per + _span!.start);
    _generation++;
    _target = null;
    if (target is _SamePage) return;
    final save = !(target is _Anchor && target.keepSaved);
    _layoutAnchor = save ? null : target;
    _turned = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Opening a chapter goes to a place; reading starts with a page turn.
      if (save) _savePosition(read: false);
      // The page count and number below the page are known now.
      setState(() {});
    });
  }

  /// How many spreads the window holds at least on each side of the open
  /// chapter, where the book has them: very short chapters come several at
  /// a time.
  static const _windowReach = 4;

  /// The open chapter, laid out as [pages], with its neighbours.
  List<_Span> _windowAround(List<ReaderPageLayout> pages) {
    List<(int, List<ReaderPageLayout>?)> side(int step) {
      final found = <(int, List<ReaderPageLayout>?)>[];
      var spreads = 0;
      for (
        var i = _chapter + step;
        i >= 0 && i < _book!.chapters.length && spreads < _windowReach;
        i += step
      ) {
        final its = _pagesFor(i);
        found.add((i, its));
        if (its == null) break;
        spreads += _spreads(its.length);
      }
      return found;
    }

    final spans = <_Span>[];
    var start = 0;
    for (final (chapter, its) in [
      ...side(-1).reversed,
      (_chapter, pages),
      ...side(1),
    ]) {
      final count = its == null ? 1 : _spreads(its.length);
      spans.add(
        _Span(
          chapter,
          start,
          count,
          its,
          its == null ? null : _textOf(chapter),
        ),
      );
      start += count;
    }
    return spans;
  }

  /// Makes the window anew around the open chapter when the reader has
  /// gone into another, or when a chapter in it was laid out since. Only
  /// while the page is at rest with no finger on it and nothing selected:
  /// the page view is replaced, and must look the same.
  void _moveWindow() {
    final controller = _controller;
    if (_target != null || controller == null || !controller.hasClients) {
      return;
    }
    if (_windowCenter == _chapter &&
        _window.every((span) => identical(span.pages, _pages[span.chapter]))) {
      return;
    }
    if (_fingers > 0 || _scrub != null) return;
    if (_selected != null || _picked != null) return;
    if (controller.position.isScrollingNotifier.value) return;
    final anchor = _currentAnchor;
    if (anchor != null) _target = _SamePage(anchor.block, anchor.offset);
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

  /// Keeps the place, and how much of the book lies before it. With [read]
  /// the book also counts as read just now, as turning a page does and
  /// jumping to one (Contents, the slider) doesn't.
  void _savePosition({required bool read}) {
    final book = _book;
    final anchor = _currentAnchor;
    if (!mounted || book == null || anchor == null) return;
    final chapter = book.chapters[_chapter];
    // There is no such chapter yet, or nothing to have read.
    if (chapter.isAwaited || book.nothingToRead) return;
    final position = ReaderPosition(chapter.key, anchor.block, anchor.offset);
    final before = ref.read(readerPositionProvider(widget.bookId));
    // The page a book first opens on says nothing yet: its place on another
    // device may still be on the way.
    if (before != null && before != position) {
      unawaited(
        _places.reached(
          widget.bookId,
          chapter.key,
          atEnd:
              !chapter.isMissing &&
              _currentPage! + _per >= _span!.pages!.length,
        ),
      );
    }
    ref
        .read(readerPositionProvider(widget.bookId).notifier)
        .save(position, read: read);
  }

  /// Runs [_settled] after the next frame, and asks for that frame: a page
  /// dragged all the way to its place ends its scroll with no animation,
  /// so none would come by itself.
  void _settleSoon() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _settled())
      ..ensureVisualUpdate();
  }

  /// After a page turn settles: saves the place, and opens the chapter
  /// turned to when it still waits for its text or pictures.
  void _settled() {
    // A chapter is about to open: this controller is on its way out.
    if (!mounted || _target != null) return;
    final shown = _shown;
    if (shown == null) return;
    final (span, _) = shown;
    if (span.pages == null) {
      // A finger still turning the page may yet turn it back.
      if (_fingers > 0) return;
      _openChapter(
        span.chapter,
        span.chapter < _chapter ? const _LastPage() : const _FirstPage(),
      );
      return;
    }
    if (_turned && _scrub == null) {
      _turned = false;
      _savePosition(read: true);
      _offerNextChapter();
    }
    setState(() {});
  }

  /// The chapters a notice has offered to translate, by key: each is offered
  /// once while the reader is open.
  final _offered = <String>{};

  /// In the last quarter of a chapter, says that the next one isn't
  /// translated and offers to start it, so it can be ready by the time the
  /// reader gets there. Left alone, the notice goes away, and the missing
  /// chapter's own page has the button too.
  void _offerNextChapter() {
    // Its button would answer a stray touch. The first page turned after
    // unlocking offers it.
    if (_locked) return;
    final book = _book;
    final page = _currentPage;
    if (book == null || page == null || !_hasNext) return;
    final count = _span!.pages!.length;
    if (book.chapters[_chapter].isMissing) return;
    if ((page + _per) * 4 < count * 3) return;
    final next = book.chapters[_chapter + 1].missing.firstOrNull;
    // One still downloading may well be translated.
    if (next == null || next.downloading || next.awaited) return;
    // It is on its way, unless that failed.
    if (ref.read(readsOnProvider) &&
        !ref
            .read(failedChaptersProvider(widget.bookId))
            .contains(next.chapterIndex)) {
      return;
    }
    if (!_offered.add(next.key)) return;
    final running =
        ref.read(activeRunProvider)?.locks(widget.bookId, next.chapterIndex) ??
        false;
    final queued = ref
        .read(translationQueueProvider)
        .items
        .any(
          (item) =>
              item.bookId == widget.bookId &&
              !item.isFinished &&
              (item.chapterIndices?.contains(next.chapterIndex) ?? true),
        );
    if (running || queued) return;
    final number =
        next.number + ref.read(chapterNumberOffsetProvider(widget.bookId));
    // From the page, so the notice is as light or dark as the reader.
    final snacks = Snacks.of(_pageAreaKey.currentContext ?? context);
    // At the bottom, as the reader has just begun at the top of a page.
    snacks.show(
      'The next chapter is not translated yet.',
      atBottom: true,
      duration: const Duration(seconds: 10),
      actionLabel: 'Translate',
      onAction: () async {
        if (!mounted) return;
        if (await _queueMissing(context, ref, widget.bookId, [next])) {
          snacks.show(
            'Chapter $number will be translated as you read.',
            kind: SnackKind.success,
            atBottom: true,
          );
        }
      },
    );
  }

  /// The place [_readOn] last looked at.
  Object? _readOnAt;

  /// In the last translated chapter, has the next one loaded or translated,
  /// when the user wants that.
  void _readOn(ReaderBook book, {required bool wanted}) {
    if (!wanted || !_readerOpened) {
      _readOnAt = null;
      return;
    }
    final chapter = book.chapters[_chapter];
    final next = book.chapters.elementAtOrNull(_chapter + 1);
    final missing = next?.missing.firstOrNull;
    final at = (
      chapter.key,
      chapter.isMissing,
      next?.key,
      missing != null,
      missing?.downloading,
    );
    if (at == _readOnAt) return;
    _readOnAt = at;
    if (chapter.isMissing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _getReady(next);
    });
  }

  /// Gets [next] loaded or translated, null standing for a chapter the book
  /// doesn't have yet.
  void _getReady(ReaderChapter? next) {
    final chapters = ref.read(nextChaptersProvider.notifier);
    final missing = next?.missing.firstOrNull;
    if (next == null) {
      unawaited(chapters.load(widget.bookId));
    } else if (missing != null && !missing.downloading && !missing.awaited) {
      unawaited(chapters.translate(widget.bookId, missing.chapterIndex));
    }
  }

  /// The stored book with the page at its end for a chapter being loaded.
  ReaderBook _withAwaited(ReaderBook stored) {
    final awaited = ref.watch(
      nextChaptersProvider.select((chapters) => chapters[widget.bookId]?.after),
    );
    if (awaited == null) return stored;
    // Made once, as a new one is taken for a change to the book.
    final made = _awaiting;
    if (made != null && identical(made.$1, stored) && made.$2 == awaited) {
      return made.$3;
    }
    final book = stored.awaiting(awaited + 1);
    _awaiting = (stored, awaited, book);
    return book;
  }

  (ReaderBook, int, ReaderBook)? _awaiting;

  /// A turn passed the middle of the page: [index] is the page shown now.
  void _pageChanged(int index) => setState(() {
    _layoutAnchor = null;
    _clearSelection();
    _scrolled = false;
    if (_scrub == null) _turned = true;
    if (_hasVoiceBar) _liftTo(0);
    // Turned a moment early, to where the sentence being read ends, the page
    // waits for the voice.
    if (index != _voiceGoal && !(_follows && _voiceIsHere)) _turnedByHand();
    _voiceGoal = null;
    final span = _shown?.$1;
    if (span != null && span.pages != null) _chapter = span.chapter;
  });

  /// The window may have waited for the finger ([_moveWindow]).
  void _fingerLifted() {
    if (_fingers > 0) _fingers--;
    if (_fingers == 0) _settleSoon();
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
    final span = _span;
    if (span != null && (current == null || index ~/ _per != current ~/ _per)) {
      controller.jumpToPage(span.start + index ~/ _per);
    }
  }

  void _endScrub(double page) {
    _scrubTo(page);
    setState(() => _scrub = null);
    _savePosition(read: false);
    // What waited for the slider can be shown now.
    _settleSoon();
  }

  /// The reader holds the volume buttons while it is the screen on top
  /// and the setting is on; a sheet, the grown selection panel or another
  /// screen over it gives them back, so the volume works there. While touch
  /// is locked they turn pages whatever the setting, as nothing else does.
  void _holdVolumeKeys(ReaderSettings settings) {
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    // While the book is read aloud they set how loud, locked or not: the
    // voice turns the pages then.
    final listening = _listening?.isOn ?? false;
    final turning = (settings.volumeKeys || _locked) && !listening;
    if (turning && onTop && !_panelExpanded) {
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
    if (_panelExpanded) return;
    _clearSelection();
    if (_window.isEmpty) return;
    final target = controller.page!.round() + delta;
    if (target < 0 || target >= _window.last.end) return;
    controller.animateToPage(
      target,
      duration: pageTurnDuration,
      curve: pageTurnCurve,
    );
  }

  // ── Search ──────────────────────────────────────────────────────────────

  /// A chapter with its text for the search to look in, wherever it is.
  Future<ReaderChapter?> _textForSearch(ReaderChapter listed) async {
    if (!mounted) return null;
    // Out of view what is held here isn't kept up to date.
    if (_texts[listed.key] case final text? when !_hidden) return text;
    final reading = ref.listenManual(
      _chapterProvider(listed).future,
      (_, _) {},
    );
    try {
      return await reading.read();
    } catch (_) {
      return null;
    } finally {
      reading.close();
    }
  }

  /// Opens the search, or puts the cursor back in it.
  void _openSearch() {
    final book = _book;
    if (book == null || book.isEmpty) return;
    if (_searching) {
      _searchFocus.requestFocus();
      return;
    }
    _setChrome(false);
    _clearSelection();
    _search.open();
  }

  void _searchChanged() {
    if (!mounted) return;
    // The next match comes into view again.
    if (_picked == null) _scrolled = false;
    setState(() {
      if (_searching == _search.isOpen) return;
      _searching = _search.isOpen;
      if (_searching) return;
      if (_picked == null) _liftTo(0);
      // The insets come back as the keyboard slides away.
      _chromeChangedAt = DateTime.now();
      _focus.requestFocus();
    });
  }

  /// The pages on screen, with the chapter they are in.
  (ReaderChapter, List<ReaderPageLayout>)? get _pagesOnScreen {
    final shown = _shown;
    if (shown == null) return null;
    final (span, page) = shown;
    final pages = span.pages;
    final text = span.text;
    if (pages == null || text == null) return null;
    return (text, pages.sublist(page, math.min(page + _per, pages.length)));
  }

  bool _isOnScreen(TextMatch match) {
    final (key, block) = match.id as _SearchId;
    final onScreen = _pagesOnScreen;
    return onScreen != null &&
        onScreen.$1.key == key &&
        onScreen.$2.any((page) => page.contains(block, match.start));
  }

  /// Where a search starts looking: at its match while that is on screen,
  /// so typing on stays there, or else from the top of the page.
  BookPlace? _searchPlace() {
    final match = _search.current;
    if (match != null && _isOnScreen(match)) {
      final (key, block) = match.id as _SearchId;
      return (chapter: key, block: block, offset: match.start);
    }
    final onScreen = _pagesOnScreen;
    if (onScreen == null) return null;
    final (chapter, pages) = onScreen;
    if (chapter.isMissing) {
      // The chapter after the page with nothing to read.
      final next = _book!.chapters.elementAtOrNull(_chapter + 1);
      return next == null ? null : (chapter: next.key, block: 0, offset: 0);
    }
    final (block, offset) = pages.first.anchor;
    return (chapter: chapter.key, block: block, offset: offset);
  }

  /// Opens the page of the match the search is at. Looking something up is
  /// not reading on, so the saved place stays until a page is turned.
  void _showMatch() {
    final match = _search.current;
    final book = _book;
    if (!mounted || match == null || book == null) return;
    if (_target == null && _isOnScreen(match)) return;
    final (key, block) = match.id as _SearchId;
    final chapter = book.indexOfKey(key);
    if (chapter < 0) return;
    _openChapter(chapter, _Anchor(block, match.start, keepSaved: true));
  }

  /// Moves the page up once it is laid out, when the match of the search or
  /// the selected text would lie under the bar at the bottom.
  void _liftSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final covered = _covered();
    if (covered == null) return;
    final (:shown, :top, :barTop, least: _, :most) = covered;
    // An edit can replace the selected words. There is nothing to bring into
    // view then, and the page stays where it was being read.
    if (_scrolled || (_picked != null && shown == null)) {
      _liftTo(math.min(_liftGoal, most));
      return;
    }
    var lift = math.max(
      0.0,
      (shown?.bottom ?? 0) + top + _matchClearance - barTop,
    );
    // A grown panel can leave less room than the selection takes: then its
    // start stays in view.
    if (_held) lift = math.min(lift, math.max(0, shown?.top ?? 0));
    _liftTo(lift);
  });

  /// Glides the page to [lift]: down the way a page turns, up a little
  /// faster, ahead of what would cover the words.
  void _liftTo(double lift, {Duration? duration}) {
    if ((lift - _liftGoal).abs() <= 0.5) return;
    _liftGoal = lift;
    final down = lift < _lift.value;
    unawaited(
      _lift
          .animateTo(
            lift,
            duration:
                duration ??
                (down ? pageTurnDuration : const Duration(milliseconds: 150)),
            curve: duration == null ? pageTurnCurve : Curves.decelerate,
          )
          .orCancel
          .catchError((_) {}),
    );
  }

  /// Moves the page when the words the voice is at would lie under its bar
  /// or the others, and no further than that takes: up as far as it goes, so
  /// that the voice can read to the end of the page. Otherwise it stays where
  /// the reader left it.
  void _liftForVoice() {
    if (!mounted || _searching || _picked != null) return;
    if (!_hasVoiceBar) return _liftTo(0);
    final covered = _covered();
    if (covered == null) return;
    final (:shown, :top, :barTop, :least, :most) = covered;
    var lift = _liftGoal.clamp(least, most);
    if (shown != null) {
      // Lifted this far the words start right under the top of the view.
      final highest = (shown.top + least).clamp(least, most);
      if (lift > highest) {
        lift = highest;
      } else if (shown.bottom + top - lift > barTop) {
        lift = highest;
      }
    }
    _liftTo(lift);
  }

  /// What the search bar, the panel or the voice's bar leaves of the page:
  /// where the match, the selected text or the words being read are on it
  /// (null when on another page), how far down the page starts, where the bar
  /// does, and the least and the most the page can move up: with its start
  /// right under the top bar, and with its end right over the other. Null
  /// when nothing is over the page, or only a panel on its way out.
  ({Rect? shown, double top, double barTop, double least, double most})?
  _covered() {
    final picked = _picked != null;
    if (_hasVoiceBar) return _coveredByVoice();
    if (_panelLeaving || (!_searching && !picked)) return null;
    final area = _pageAreaKey.currentContext?.findRenderObject();
    final bar = (picked ? _panelBoxKey : _searchBarKey).currentContext
        ?.findRenderObject();
    if (area is! RenderBox || bar is! RenderBox || !bar.hasSize) return null;
    Rect? shown;
    for (final page in _pagesOnScreen?.$2 ?? const <ReaderPageLayout>[]) {
      final content = _pageContents[page];
      final rect = picked
          ? content?.rectOf(_pickedRanges, area)
          : content?.currentMatchIn(area);
      if (rect != null) shown = shown?.expandToInclude(rect) ?? rect;
    }
    final reader = context.findRenderObject()! as RenderBox;
    // The panel counts as the size it is growing or shrinking to, so the
    // page goes there in one movement instead of after each frame of it.
    final resting = picked ? _panelKey.currentState?.restingHeight : null;
    final barTop = bar
        .localToGlobal(
          Offset(0, resting == null ? 0 : bar.size.height - resting),
          ancestor: reader,
        )
        .dy;
    final top = _pagePadding?.top ?? 0;
    return (
      shown: shown,
      top: top,
      barTop: barTop,
      least: 0,
      most: math.max(0.0, area.size.height + top - barTop),
    );
  }

  ({Rect? shown, double top, double barTop, double least, double most})?
  _coveredByVoice() {
    final area = _pageAreaKey.currentContext?.findRenderObject();
    final reader = context.findRenderObject();
    if (area is! RenderBox || reader is! RenderBox) return null;
    Rect? shown;
    if (_pagesOnScreen case (final chapter, final pages)?) {
      final words = _spokenRanges(chapter);
      for (final page in pages) {
        final rect = _pageContents[page]?.rectOf(words, area);
        if (rect != null) shown = shown?.expandToInclude(rect) ?? rect;
      }
    }
    double heightOf(GlobalKey key) =>
        switch (key.currentContext?.findRenderObject()) {
          final RenderBox bar when bar.hasSize => bar.size.height,
          _ => 0,
        };
    // Where the bar goes, not where it is on its way there.
    final under = _chrome
        ? heightOf(_bottomBarKey) + _overBottomBar
        : _underVoiceBar;
    final barTop = reader.size.height - under - ListeningBar.height;
    final top = _pagePadding?.top ?? 0;
    return (
      shown: shown,
      top: top,
      barTop: barTop,
      least: _chrome ? math.min(0.0, top - heightOf(_topBarKey)) : 0.0,
      most: math.max(0.0, area.size.height + top - barTop),
    );
  }

  /// The room between the voice's bar and what is under it: the other bar,
  /// or the screen's edge.
  static const _overBottomBar = 4.0;
  double get _underVoiceBar => 8 + MediaQuery.paddingOf(context).bottom;

  /// Scrolls the page by [delta] while something covers part of it, to read
  /// what is under there or what was moved off the top.
  void _scrollPage(double delta) {
    final covered = _covered();
    if (covered == null) return;
    final (:shown, :top, :barTop, :least, :most) = covered;
    // A selection near the end can be moved up a little further than that.
    final to = (_lift.value + delta).clamp(
      math.min<double>(least, _lift.value),
      math.max<double>(most, _lift.value),
    );
    _scrolled = _searching || _picked != null;
    _liftGoal = to;
    _lift.value = to;
    // The menu by the words doesn't move along.
    ContextMenuController.removeAny();
    // Nor should the handles be drawn over the panel or the phone's own bar.
    if (_picked != null &&
        !_held &&
        shown != null &&
        (shown.bottom + top - to > barTop || shown.top + top - to < 0)) {
      setState(_holdSelection);
    }
  }

  /// Lets the page glide on as the finger leaves it.
  void _letPageGo(double velocity) {
    final covered = _covered();
    if (covered == null || velocity.abs() < 100) return;
    _liftTo(
      (_lift.value - velocity * 0.15).clamp(
        math.min<double>(covered.least, _lift.value),
        math.max<double>(covered.most, _lift.value),
      ),
      duration: const Duration(milliseconds: 350),
    );
  }

  /// Scrolls the page by [delta] of the mouse's wheel if the voice's bar is
  /// over it and there is more to see that way. Otherwise the wheel turns it.
  bool _wheelScrolls(double delta) {
    if (!_hasVoiceBar || delta == 0) return false;
    final covered = _covered();
    if (covered == null) return false;
    final room = delta > 0
        ? covered.most - _liftGoal
        : _liftGoal - covered.least;
    if (room < 1) return false;
    _scrollPage(delta);
    return true;
  }

  /// The room kept between a match and the bar, which the handles of a
  /// selection need too.
  static const _matchClearance = 24.0;

  // ── Selection and flags ─────────────────────────────────────────────────

  /// Drops the selection and the panel about it, unless the panel has grown:
  /// a conversation isn't lost to something moving behind it.
  void _clearSelection() {
    if (_panelExpanded) return;
    if (_selected != null) _dropPageSelection();
    if (_picked != null) _dropPicked();
  }

  void _dropPicked() {
    _picked = null;
    _pickedRanges = const [];
    _held = false;
    _scrolled = false;
    _panelLeaving = false;
    if (!_searching) _liftTo(0);
    // The insets come back as the keyboard slides away.
    _chromeChangedAt = DateTime.now();
  }

  void _dropPageSelection() {
    _selected = null;
    _selectedPage = null;
    _selectionGeneration++;
  }

  /// Ends the page's own selection, with its handles and menu, and keeps
  /// the words marked for the panel.
  void _holdSelection() {
    if (_picked == null || _held) return;
    _held = true;
    _dropPageSelection();
  }

  /// A selection was made or changed and the finger is up: opens the panel
  /// on it. Looked at a frame later, once the page knows all of it.
  void _selectionSettled() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final page = _selectedPage;
        final selected = _selected;
        final book = _book;
        if (!mounted || page == null || selected == null || book == null) {
          return;
        }
        final passages = _selectedPassages();
        // Chapter titles have nothing to explain, edit or flag.
        if (passages.isEmpty) {
          if (_picked != null) setState(_dropPicked);
          return;
        }
        final chapter = _span!.text!;
        final untranslated = _untranslatedOnChapter;
        setState(() {
          _held = false;
          _pickedRanges = [
            for (final (index, a, b)
                in _pageContents[page]?.selectedRanges() ??
                    const <(int, int, int)>[])
              if (page.items[index] case final TextSlice item)
                _heldRange(chapter, item, math.min(a, b), math.max(a, b)),
          ];
          _picked = PanelSelection(
            text: selected,
            passages: passages,
            place: _placeOf(chapter, _pickedRanges),
            flagged: _flaggedOnChapter,
            original: book.original,
            untranslated: passages.every((p) => untranslated.contains(p.ref)),
          );
        });
        _setChrome(false);
      })
      ..ensureVisualUpdate();
  }

  /// Which words of their paragraph the selected ones are. Words over
  /// several paragraphs hardly come up twice.
  static SelectedPlace? _placeOf(
    ReaderChapter chapter,
    List<_HeldRange> ranges,
  ) {
    if (ranges.length != 1) return null;
    final range = ranges.single;
    final block = chapter.blocks[range.block] as ReaderTextBlock;
    return SelectedPlace.of(block.text.plain, range.start, range.end);
  }

  static _HeldRange _heldRange(
    ReaderChapter chapter,
    TextSlice item,
    int start,
    int end,
  ) {
    final text = (chapter.blocks[item.block] as ReaderTextBlock).text.plain;
    final from = (item.start + start).clamp(0, text.length);
    final to = (item.start + end).clamp(from, text.length);
    return _HeldRange(
      chapter.key,
      item.block,
      from,
      to,
      text.substring(from, to),
    );
  }

  /// The panel starts to slide away: the page comes down with it, and takes
  /// taps again at once.
  void _panelLeaves() {
    // The menu by the words doesn't move along.
    ContextMenuController.removeAny();
    setState(() {
      _panelExpanded = false;
      _panelLeaving = true;
      if (!_searching) _liftTo(0);
    });
  }

  /// The panel closed itself.
  void _panelClosed() {
    setState(() {
      _panelExpanded = false;
      _clearSelection();
    });
    // Not when the conversation went on in the Assistant.
    if (_onTop) _focus.requestFocus();
  }

  void _panelGrew(bool expanded) {
    if (expanded == _panelExpanded) return;
    setState(() => _panelExpanded = expanded);
  }

  List<SelectedPassage> _selectedPassages() {
    final selected = _selected;
    final page = _selectedPage;
    final chapter = _span?.text;
    if (selected == null || page == null || chapter == null) return const [];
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

  /// The paragraphs a bookmark on [page] can go to, by their first block:
  /// those that start on it, or else the one it is in the middle of.
  static List<int> _markable(ReaderChapter chapter, ReaderPageLayout page) {
    final here = <int>[];
    final starting = <int>[];
    for (final item in page.items) {
      if (item is! TextSlice) continue;
      final ref = (chapter.blocks[item.block] as ReaderTextBlock).ref;
      if (ref == null) continue;
      var first = item.block;
      while (first > 0) {
        final before = chapter.blocks[first - 1];
        if (before is! ReaderTextBlock || before.ref != ref) break;
        first--;
      }
      if (here.contains(first)) continue;
      here.add(first);
      if (first == item.block && item.start == 0) starting.add(first);
    }
    return starting.isEmpty ? here : starting;
  }

  /// The bookmarks on [page] of [chapter].
  static List<ReaderBookmark> _bookmarksOn(
    List<ReaderBookmark> all,
    ReaderChapter chapter,
    ReaderPageLayout page,
  ) {
    if (!all.any((b) => b.number == chapter.number)) return const [];
    final paragraphs = {
      for (final block in _markable(chapter, page))
        (chapter.blocks[block] as ReaderTextBlock).ref!.number,
    };
    return [
      for (final b in all)
        if (b.number == chapter.number && paragraphs.contains(b.paragraph)) b,
    ];
  }

  /// Puts a bookmark on the page shown, or takes off those it has.
  Future<void> _toggleBookmark() async {
    final onScreen = _pagesOnScreen;
    if (onScreen == null) return;
    final (chapter, pages) = onScreen;
    final all = ref.read(readerBookmarksProvider(widget.bookId));
    final dao = ref.read(databaseProvider).bookmarksDao;
    final here = [
      for (final page in pages) ..._bookmarksOn(all, chapter, page),
    ];
    if (here.isNotEmpty) {
      await dao.removeBookmarks(here.map((b) => b.id));
      return;
    }
    final block = pages.expand((p) => _markable(chapter, p)).firstOrNull;
    if (block == null) return;
    final paragraph = (chapter.blocks[block] as ReaderTextBlock).ref!;
    await dao.addBookmark(
      widget.bookId,
      paragraph.chapterIndex,
      paragraph.number - 1,
    );
  }

  Set<ParagraphRef> get _flaggedOnChapter => {
    for (final block in _open?.blocks ?? const <ReaderBlock>[])
      if (block is ReaderTextBlock && block.flagged && block.ref != null)
        block.ref!,
  };

  /// The paragraphs of the chapter that show the original in gray.
  Set<ParagraphRef> get _untranslatedOnChapter => {
    if (!(_book?.original ?? true))
      for (final block in _open?.blocks ?? const <ReaderBlock>[])
        if (block is ReaderTextBlock && block.untranslated) ?block.ref,
  };

  /// Translates the paragraphs of the selection that have no translation.
  void _translateSelection() {
    final aliases = {for (final p in _picked!.passages) p.ref.alias};
    setState(_clearSelection);
    _translate(aliases);
  }

  void _translate(Set<String> aliases) => translatePassagesAgain(
    context,
    ref,
    widget.bookId,
    aliases: aliases,
    first: true,
  );

  /// Offers to translate the paragraph at [position] when it shows the
  /// original in gray.
  void _offerTranslation(ReaderPageLayout layout, Offset position) {
    final block = _pageContents[layout]?.textAt(position);
    final paragraph = block?.ref;
    if (paragraph == null || !_untranslatedOnChapter.contains(paragraph)) {
      return;
    }
    Snacks.of(context).info(
      'This paragraph has no translation yet.',
      actionLabel: 'Translate',
      onAction: () {
        if (mounted) _translate({paragraph.alias});
      },
    );
  }

  void _openInReview() {
    final passages = _picked!.passages;
    final first = passages.first.ref;
    ref.read(selectedReviewChapterProvider(widget.bookId).notifier).state =
        first.chapterIndex;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = [
      for (final passage in passages) passage.ref.alias,
    ];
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
          onOpen: (index, {paragraph}) {
            Navigator.pop(context);
            _openChapter(
              index,
              paragraph == null ? const _FirstPage() : _Paragraph(paragraph),
            );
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
    if (_searching) _search.setTexts();
    final previous = _book;
    // The chapter after those in the page view counts too: the view may end
    // where the book did.
    final int shownTo =
        1 + math.max(_chapter, _window.lastOrNull?.chapter ?? 0);
    if (previous != null &&
        !book.isEmpty &&
        !previous.isEmpty &&
        book.startsLike(previous, shownTo)) {
      // Only a title or a flag, or a chapter further on, as when one is
      // loaded or translated while another is read: nothing here moves.
      _book = book;
      _pages.removeWhere((index, _) => index > shownTo);
      return;
    }
    _holdSelection();
    // The place a new layout is holding wins over the start of the page
    // on screen, which lies before it.
    final anchor = _layoutAnchor ?? _currentAnchor;
    final open =
        previous != null && _chapter >= 0 && _chapter < previous.chapters.length
        ? previous.chapters[_chapter]
        : null;
    final key = open?.key;
    _book = book;
    _keepPages(previous, book);
    if (book.isEmpty) {
      _chapter = -1;
      return;
    }
    if (open != null && open.isAwaited && book.indexOfKey(open.key) < 0) {
      // The chapter waited for is in, or there is none after all.
      _target = _chapter < book.chapters.length
          ? const _FirstPage()
          : const _LastPage();
      _chapter = _chapter.clamp(0, book.chapters.length - 1);
      return;
    }
    if (key != null) {
      // The same book changed (a chapter was translated): stay in place.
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
      // A new book opens on its first page of text.
      _chapter = math.max(0, book.chapters.indexWhere((c) => !c.isMissing));
      _target = const _FirstPage();
    }
  }

  /// Moves the laid out pages of [previous] to where their chapters are in
  /// [book], and drops the rest. Laying out all the chapters around the
  /// reader at once would hold up the next page turn.
  void _keepPages(ReaderBook? previous, ReaderBook book) {
    final before = Map.of(_pages);
    _pages.clear();
    if (previous == null || previous.original != book.original) return;
    for (final MapEntry(key: index, value: pages) in before.entries) {
      final chapter = previous.chapters.elementAtOrNull(index);
      // One waiting for its pictures is laid out again when they are in.
      if (chapter == null || chapter.isMissing || _loading.contains(index)) {
        continue;
      }
      final now = book.indexOfKey(chapter.key);
      if (now >= 0 && !book.chapters[now].isMissing) _pages[now] = pages;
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
    _english =
        Languages.baseOf(ref.watch(targetLanguageProvider)) ==
        Languages.english;
    final colors = ReaderColors.of(
      settings.theme,
      Theme.of(context).brightness,
    );

    final stored = bookAsync.value;
    final book = stored == null ? null : _withAwaited(stored);
    final readsOn = ref.watch(readsOnProvider);
    Widget body;
    if (book == null) {
      body = SafeArea(
        child: bookAsync.hasError
            ? _Message('Could not open the book: ${bookAsync.error}', colors)
            : const Center(child: CircularProgressIndicator()),
      );
    } else {
      // A change to the book waits for the page being turned; [_settled]
      // builds again once it lies still.
      if (_book == null || !_turning) {
        _takeBook(book);
        _layStaleAgain();
      }
      final shown = _book!;
      if (!shown.isEmpty) _readOn(shown, wanted: readsOn);
      // The reader keeps the page inside the safe area itself, while its
      // bars reach out behind the status and navigation bars.
      body = shown.isEmpty
          ? SafeArea(
              child: _Message('There is nothing to read here yet.', colors),
            )
          : _reader(context, shown, settings, colors);
    }

    return Theme(
      data: Theme.of(context).copyWith(
        brightness: colors.brightness,
        iconTheme: IconThemeData(color: colors.muted),
        textSelectionTheme: TextSelectionThemeData(
          selectionColor: colors.selection,
        ),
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
        // Back unlocks touch, and shuts the selection's panel and the
        // search, before it leaves the book.
        child: PopScope(
          canPop: !_locked && !_searching && _picked == null,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_locked) {
              _unlock();
            } else if (_picked != null) {
              unawaited(_panelKey.currentState?.back());
            } else {
              _search.close();
            }
          },
          child: ColoredBox(
            color: colors.background,
            child: AbsorbPointer(absorbing: _locked, child: body),
          ),
        ),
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
    _findTopWords();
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
        if (_following.length > _window.length + 2 * _keptAround) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _dropFarChapters(),
          );
        }
        if (pages == null) {
          if (_failed[chapter.key] case final error?) {
            return _Message('Could not open the chapter: $error', colors);
          }
          return _open == null
              ? _LateSpinner(colors, key: ValueKey(chapter.key))
              : _Message('Loading pictures…', colors, busy: true);
        }
        // Get the neighbours ready, so turning into them is seamless. While
        // a page turns only their text is loaded: laying out a long chapter
        // takes longer than a frame, and the turn would stutter.
        if (_turning) {
          if (_chapter > 0) _textOf(_chapter - 1);
          if (_hasNext) _textOf(_chapter + 1);
        } else {
          _pagesFor(_chapter - 1);
          _pagesFor(_chapter + 1);
          if (_target == null) {
            for (final span in _window) {
              _pagesFor(span.chapter);
            }
          }
        }
        _moveWindow();
        _resolveTarget(pages);

        final window = _window;
        final padding = EdgeInsets.symmetric(
          horizontal: margin,
          vertical: vertical,
        );
        return NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _settleSoon();
            return false;
          },
          child: Listener(
            onPointerDown: (_) => _fingers++,
            onPointerUp: (_) => _fingerLifted(),
            onPointerCancel: (_) => _fingerLifted(),
            child: _SystemSwipeEdges(
              child: PageView.builder(
                key: ValueKey(_generation),
                controller: _controller,
                itemCount: window.last.end,
                // The physics snap to pages themselves, in a tap's time.
                pageSnapping: false,
                physics: _PageTurnPhysics(
                  parent: ScrollConfiguration.of(
                    context,
                  ).getScrollPhysics(context),
                ),
                // Fires as soon as a turn passes the middle of the page, so
                // the page number and slider follow taps, swipes and the
                // volume buttons right away rather than after the turn
                // settles.
                onPageChanged: _pageChanged,
                itemBuilder: (context, index) {
                  final span = window.firstWhere((s) => index < s.end);
                  final its = span.pages;
                  if (its == null) return const SizedBox.shrink();
                  final start = (index - span.start) * _per;
                  return _spread(
                    // What is missing may have changed; the page is the same.
                    span.text!.isMissing
                        ? book.chapters[span.chapter]
                        : span.text!,
                    its.sublist(start, math.min(start + _per, its.length)),
                    typography,
                    colors,
                    padding,
                  );
                },
              ),
            ),
          ),
        );
      },
    );

    final bookmarks = ref.watch(readerBookmarksProvider(widget.bookId));
    final onScreen = _pagesOnScreen;
    final page = _shownPage;
    final pages = _pages[_chapter];
    final status = pages == null
        ? ''
        : chapter.isMissing
        ? chapter.isDownloading
              ? 'Downloading'
              : chapter.isAwaited
              ? 'Loading'
              : 'Not translated'
        : 'Chapter ${_ordinal(book, _chapter)} of '
              '${_ordinal(book, book.chapters.length - 1)}'
              ' · ${_pagesLabel(page ?? 0, pages.length)}';

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        final keyboard = HardwareKeyboard.instance;
        // Typing in the panel turns no pages, nor does anything while it has
        // grown over them.
        if (_panelExpanded || _panelFocus.hasFocus) {
          if (key != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyF &&
            (keyboard.isControlPressed || keyboard.isMetaPressed)) {
          _openSearch();
          return KeyEventResult.handled;
        }
        // Typing in the search bar turns no pages.
        if (_searchFocus.hasFocus) return KeyEventResult.ignored;
        if (key == LogicalKeyboardKey.space && (_listening?.isOn ?? false)) {
          if (event is KeyDownEvent) _toggleVoice();
          return KeyEventResult.handled;
        }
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
          title: chapter.isMissing
              ? _missingLabel(
                  chapter.missing,
                  ref.watch(chapterNumberOffsetProvider(widget.bookId)),
                )
              : chapter.title.isEmpty
              ? book.title
              : chapter.title,
          colors: colors,
          onContents: _showContents,
          onSearch: _openSearch,
          onSettings: _showSettings,
          onClose: () => Navigator.of(context).maybePop(),
          bookmarked:
              onScreen != null &&
              onScreen.$2.any(
                (p) => _bookmarksOn(bookmarks, onScreen.$1, p).isNotEmpty,
              ),
          onBookmark:
              onScreen != null &&
                  onScreen.$2.any((p) => _markable(onScreen.$1, p).isNotEmpty)
              ? _toggleBookmark
              : null,
          onListen: _canListen(book) && !chapter.isMissing ? _headphones : null,
          listening: _listening?.isOn ?? false,
          // Only where there are volume buttons to turn pages with.
          onLock: VolumeKeys.supported ? _lock : null,
        ),
        pageArea: Listener(
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent) return;
            GestureBinding.instance.pointerSignalResolver.register(event, (e) {
              if (_picked != null) {
                _scrollPage((e as PointerScrollEvent).scrollDelta.dy);
                return;
              }
              final now = DateTime.now();
              if (_wheelScrolls((e as PointerScrollEvent).scrollDelta.dy)) {
                // The page turns with the next push, not at the end of this.
                _lastWheel = now;
                return;
              }
              if (now.difference(_lastWheel) <
                  const Duration(milliseconds: 250)) {
                return;
              }
              final dy = e.scrollDelta.dy;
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
    final covered = _searching || _picked != null;
    if (covered) _liftSoon();
    final hasVoiceBar = _hasVoiceBar;
    final scrolls = covered || hasVoiceBar;
    final words = hasVoiceBar ? _wordsToMark : null;
    final voiceLift = (
      hasVoiceBar,
      covered,
      _chrome,
      _generation,
      _chapter,
      _shownPage,
      words?.chapter,
      words?.ranges.firstOrNull,
    );
    if (voiceLift != _voiceLift) {
      _voiceLift = voiceLift;
      WidgetsBinding.instance.addPostFrameCallback((_) => _liftForVoice());
    }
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
              // Always there, so that the pages under it stay the same ones.
              // A mouse drags to select, and scrolls with its wheel.
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                supportedDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.trackpad,
                },
                onVerticalDragUpdate: scrolls
                    ? (details) => _scrollPage(-details.delta.dy)
                    : null,
                onVerticalDragEnd: scrolls
                    ? (details) =>
                          _letPageGo(details.velocity.pixelsPerSecond.dy)
                    : null,
                child: AnimatedBuilder(
                  animation: _lift,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, -_lift.value),
                    child: child,
                  ),
                  child: KeyedSubtree(key: _pageAreaKey, child: pageArea),
                ),
              ),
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
        if (_searching)
          Positioned(
            left: 12,
            right: 12,
            bottom:
                12 +
                math.max(
                  MediaQuery.viewInsetsOf(context).bottom,
                  MediaQuery.paddingOf(context).bottom,
                ),
            // The selection's panel takes its place for a while.
            child: Offstage(
              offstage: _picked != null,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  key: _searchBarKey,
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: _ReaderSearchBar(
                    controller: _search,
                    focusNode: _searchFocus,
                    colors: colors,
                  ),
                ),
              ),
            ),
          ),
        if (_chrome)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: KeyedSubtree(key: _topBarKey, child: bar(topBar, top: true)),
          ),
        if (_chrome || hasVoiceBar)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasVoiceBar) ...[
                  if (_voiceChip(colors) case final chip?)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: chip,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: _voiceBar(colors),
                  ),
                ],
                if (!hasVoiceBar)
                  KeyedSubtree(
                    key: _bottomBarKey,
                    child: bar(bottomBar, top: false),
                  )
                else
                  // The voice's bar goes up and down with the other one.
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    alignment: Alignment.topCenter,
                    child: _chrome
                        ? Padding(
                            padding: const EdgeInsets.only(top: _overBottomBar),
                            child: KeyedSubtree(
                              key: _bottomBarKey,
                              child: bar(bottomBar, top: false),
                            ),
                          )
                        : SizedBox(
                            width: double.infinity,
                            height: _underVoiceBar,
                          ),
                  ),
              ],
            ),
          ),
        // Says why the page doesn't answer, in the margin under the text.
        if (_locked)
          Positioned(
            left: 0,
            right: 0,
            bottom: _pageInsets(context).bottom + 2,
            child: Icon(
              Icons.lock_outline,
              key: const Key('reader-locked'),
              size: 12,
              color: colors.muted,
              semanticLabel: 'Touch is locked. Go back to unlock.',
            ),
          ),
        if (_picked case final picked?)
          Positioned.fill(
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _liftSoon();
                return true;
              },
              child: Theme(
                data: colors.panelTheme,
                child: SelectionPanel(
                  key: _panelKey,
                  boxKey: _panelBoxKey,
                  bookId: widget.bookId,
                  selection: picked,
                  focusNode: _panelFocus,
                  onHold: () => setState(_holdSelection),
                  onExpanded: _panelGrew,
                  onScrollPage: _scrollPage,
                  onPageLetGo: _letPageGo,
                  onClosing: _panelLeaves,
                  onClosed: _panelClosed,
                  onTranslate: _translateSelection,
                  onReview: _openInReview,
                  openAssistant: () => BookRoutes.openWork(
                    context,
                    widget.bookId,
                    tab: assistantTabIndex,
                  ),
                ),
              ),
            ),
          ),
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

  /// Which of the chapters with something to read the one at [index] is,
  /// from 1.
  static int _ordinal(ReaderBook book, int index) =>
      book.chapters.take(index + 1).where((c) => !c.isMissing).length;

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
    EdgeInsets padding,
  ) {
    if (_per == 1 || chapter.isMissing) {
      return _pageView(chapter, layouts.single, typography, colors, padding);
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
                ? _pageView(chapter, layouts[i], typography, colors, padding)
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
    EdgeInsets padding,
  ) {
    if (chapter.isMissing) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _pageTapped,
        child: Padding(
          padding: padding,
          child: chapter.isDownloading
              ? _DownloadingPage(
                  key: ValueKey(chapter.key),
                  bookId: widget.bookId,
                  chapter: chapter.missing.first,
                  colors: colors,
                )
              : chapter.isAwaited
              ? _AwaitedPage(
                  bookId: widget.bookId,
                  chapter: chapter.missing.first,
                  colors: colors,
                )
              : _MissingPage(
                  bookId: widget.bookId,
                  wholeBook: _book!.nothingToRead,
                  missing: chapter.missing,
                  colors: colors,
                ),
        ),
      );
    }
    final content = _PageContent(
      registry: _pageContents,
      chapter: chapter,
      layout: layout,
      typography: typography,
      colors: colors,
      images: _images,
      search: _searching ? _search : null,
      held: _held ? _pickedRanges : const [],
      spoken: _spokenRanges(chapter),
      spokenWaits: !(_listening?.isGoing ?? false),
      onSelectionSettled: _selectionSettled,
      onSuggestedTitle: chapter.suggestedTitle == null || chapter.number == null
          ? null
          : () => showSuggestedTitle(
              context,
              bookId: widget.bookId,
              chapterIndex: chapter.number! - 1,
            ),
    );
    final marked = _bookmarksOn(
      ref.watch(readerBookmarksProvider(widget.bookId)),
      chapter,
      layout,
    ).isNotEmpty;
    final page = Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: padding,
            child: ClipRect(child: content),
          ),
        ),
        // A ribbon in the margin, clear of the text.
        if (marked)
          Positioned(
            top: 0,
            right: 8,
            child: Icon(
              Icons.bookmark,
              key: const Key('reader-page-bookmark'),
              size: math.min(20, padding.top),
              color: colors.muted,
            ),
          ),
      ],
    );
    return SelectionArea(
      key: ValueKey(('selection', _selectionGeneration)),
      onSelectionChanged: (content) {
        final text = content?.plainText;
        final hasText = text != null && text.trim().isNotEmpty;
        _selected = hasText ? text : null;
        _selectedPage = hasText ? layout : null;
        if (hasText || _held || _picked == null || !mounted) return;
        // The selection goes when the panel takes the focus; the words stay
        // marked for it.
        setState(
          _panelExpanded || _panelFocus.hasFocus ? _holdSelection : _dropPicked,
        );
      },
      contextMenuBuilder: (context, state) {
        final selected = _selected;
        ContextMenuButtonItem item(String label, VoidCallback action) =>
            ContextMenuButtonItem(
              label: label,
              onPressed: () {
                state.hideToolbar();
                action();
              },
            );
        // The platform's own items but for copying and selecting: Android
        // adds one for every app that takes text.
        ContextMenuButtonItem? own(ContextMenuButtonType type) => state
            .contextMenuButtonItems
            .where((item) => item.type == type)
            .firstOrNull;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: state.contextMenuAnchors,
          // What works on the translation is in the panel at the bottom.
          buttonItems: [
            ?own(ContextMenuButtonType.copy),
            if (selected != null)
              item(
                'Search the web',
                () => searchTheWeb(this.context, selected),
              ),
            if (_book case final book? when _canListen(book))
              if (_selectionStart() case final place?)
                item('Listen from here', () {
                  setState(_clearSelection);
                  unawaited(_listen(from: place));
                }),
            ?own(ContextMenuButtonType.selectAll),
          ],
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          if (_panelFocus.hasFocus &&
              MediaQuery.viewInsetsOf(context).bottom > 0) {
            // Puts the keyboard away; the question stays.
            _focus.requestFocus();
            return;
          }
          if (_selected != null || _picked != null) {
            setState(_clearSelection);
            return;
          }
          if (_pageTapped(details)) {
            _offerTranslation(layout, details.globalPosition);
          }
        },
        child: page,
      ),
    );
  }

  /// A tap on the page: at a side it turns the page, in the middle it
  /// shows or hides the bars. Returns whether it did the latter.
  bool _pageTapped(TapUpDetails details) {
    // Measured across the whole reader, as one of two pages side by side
    // has only half of it.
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
    } else if (_searching) {
      // Puts the keyboard away to read around the match.
      _focus.requestFocus();
    } else {
      _setChrome(!_chrome);
      return true;
    }
    return false;
  }
}
