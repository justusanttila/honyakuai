import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:conversation_ui/conversation_ui.dart';

import '../domain/reader_document.dart';

/// A place in the open book: a chapter, a block of it and an offset into
/// that block's text.
typedef BookPlace = ({String chapter, int block, int offset});

/// Finds words anywhere in the open book, which is too long to hold: only
/// how many matches each chapter has is kept, and the text of the one
/// chapter gone to is read.
///
/// The chapters are looked through a few at a time from the reader's place
/// on, so the nearest match shows at once and the count grows to its end.
class BookSearch extends TextSearchController {
  BookSearch({
    required this.book,
    required this.place,
    required this.count,
    required this.load,
    required this.show,
  });

  /// The open book, which may have changed since the last look.
  final ReaderBook? Function() book;

  /// Where the reader is.
  final BookPlace? Function() place;

  /// How many matches the text of each of some chapters has.
  final Future<List<int>> Function(List<ReaderChapter> chapters, String query)
  count;

  /// A chapter with its text.
  final Future<ReaderChapter?> Function(ReaderChapter chapter) load;

  /// Opens the page of [current].
  final void Function() show;

  /// How many chapters are looked through at a time: few at first, so that
  /// no frame waits long for them, and more while there is little in them.
  static const _step = 20;
  static const _mostAtOnce = 160;

  bool _isOpen = false;
  bool _disposed = false;
  String _query = '';
  RegExp? _pattern;

  /// The matches of each chapter that has any, by its key, and in all.
  Map<String, int> _counts = {};
  int _total = 0;
  TextMatch? _current;
  int _index = -1;

  /// Raised by each new search, which ends the ones before.
  int _turn = 0;
  bool _looking = false;

  /// Whether the book changed while it was looked through.
  bool _changed = false;
  Future<void> _done = Future.value();
  Future<void> _stepping = Future.value();
  Timer? _again;

  @override
  bool get isOpen => _isOpen;

  @override
  String get query => _query;

  /// Null also until the first match is found, when there is nothing to say
  /// yet.
  @override
  RegExp? get pattern =>
      _isOpen && !(_looking && _total == 0) ? _pattern : null;

  @override
  List<TextMatch> get matches => _Matches(_total, _current, _index);

  @override
  int get currentIndex => _index;

  @override
  TextMatch? get current => _current;

  @override
  bool hasMatchesIn(Object id) => pattern != null;

  /// Opens the search; the words of the last one are looked for again.
  /// [texts] isn't used, as the book is read from the database.
  @override
  void open([List<SearchableText> texts = const []]) {
    _isOpen = true;
    _start(place());
  }

  @override
  void close() {
    if (!_isOpen) return;
    _isOpen = false;
    _again?.cancel();
    _turn++;
    _clear();
    notifyListeners();
  }

  /// Looks again soon after the book changed. The reader stays at the match
  /// they were at, and nothing moves.
  @override
  void setTexts([List<SearchableText> texts = const []]) {
    if (!_isOpen || _pattern == null) return;
    _changed = _looking;
    if (_looking) return;
    _again?.cancel();
    _again = Timer(const Duration(milliseconds: 500), _refresh);
  }

  @override
  void search(String query) {
    if (query == _query) return;
    _query = query;
    _pattern = SearchPattern.of(query);
    _start(place(), move: true);
  }

  @override
  void next() => _go(1);

  @override
  void previous() => _go(-1);

  void _clear() {
    _counts = {};
    _total = 0;
    _current = null;
    _index = -1;
    _looking = false;
    _changed = false;
  }

  void _start(BookPlace? from, {bool move = false}) {
    _again?.cancel();
    final turn = ++_turn;
    _clear();
    final book = this.book();
    if (_pattern != null && book != null) {
      _looking = true;
      _done = _look(turn, book, from, move: move);
    }
    notifyListeners();
  }

  bool _stale(int turn) => _disposed || turn != _turn;

  List<ReaderChapter> _readable(ReaderBook book) => [
    for (final chapter in book.chapters)
      if (!chapter.isMissing) chapter,
  ];

  /// The matches of the words in [chapters], a few at a time as [found]
  /// gets them; stops when it answers false.
  Future<void> _countIn(
    List<ReaderChapter> chapters,
    Future<bool> Function(List<ReaderChapter> chapters, List<int> counts) found,
  ) async {
    final pattern = _pattern!;
    var step = _step;
    for (var i = 0; i < chapters.length;) {
      final part = chapters.skip(i).take(step).toList();
      i += part.length;
      final counts = await count(part, _query);
      for (final (j, chapter) in part.indexed) {
        counts[j] += pattern.allMatches(chapter.title).length;
      }
      if (!await found(part, counts)) return;
      step = counts.fold(0, (a, b) => a + b) > 400
          ? _step
          : math.min(step * 2, _mostAtOnce);
    }
  }

  Future<void> _look(
    int turn,
    ReaderBook book,
    BookPlace? from, {
    required bool move,
  }) async {
    final chapters = _readable(book);
    final at = from == null
        ? 0
        : chapters.indexWhere((c) => c.key == from.chapter);
    final start = at < 0 ? 0 : at;
    final told = Stopwatch()..start();
    var here = false;
    await _countIn([...chapters.skip(start), ...chapters.take(start)], (
      part,
      counts,
    ) async {
      if (_stale(turn)) return false;
      for (final (i, chapter) in part.indexed) {
        if (counts[i] == 0) continue;
        _counts[chapter.key] = counts[i];
        _total += counts[i];
      }
      for (final (i, chapter) in part.indexed) {
        if (here) break;
        // Past the end the book starts over: those come before the reader.
        if (counts[i] == 0 || chapters.indexOf(chapter) < start) continue;
        final its = await _matchesOf(chapter);
        if (_stale(turn)) return false;
        final first = from != null && chapter.key == from.chapter
            ? its.indexWhere((m) => !_isBefore(m, from))
            : its.isEmpty
            ? -1
            : 0;
        if (first < 0) continue;
        here = true;
        _moveTo(its[first], first, show: move);
      }
      _count();
      if (told.elapsedMilliseconds > 200) {
        told.reset();
        notifyListeners();
      }
      return true;
    });
    if (_stale(turn)) return;
    if (!here && _total > 0) {
      // Nothing from here on: the last one before.
      final last = chapters.lastWhere((c) => _counts.containsKey(c.key));
      final its = await _matchesOf(last);
      if (_stale(turn)) return;
      if (its.isNotEmpty) _moveTo(its.last, its.length - 1, show: move);
    }
    _looking = false;
    _count();
    notifyListeners();
    if (_changed) setTexts();
  }

  Future<void> _refresh() async {
    final book = this.book();
    if (!_isOpen || _looking || _pattern == null || book == null) return;
    final turn = ++_turn;
    final counts = <String, int>{};
    await _countIn(_readable(book), (part, its) async {
      if (_stale(turn)) return false;
      for (final (i, chapter) in part.indexed) {
        if (its[i] > 0) counts[chapter.key] = its[i];
      }
      return true;
    });
    if (_stale(turn)) return;
    final was = _current;
    _counts = counts;
    _total = counts.values.fold(0, (a, b) => a + b);
    if (was == null || _total == 0) {
      // The first one, if there is one now.
      _current = null;
      _start(place());
      return;
    }
    final (key, block) = was.id as (String, int);
    final from = (chapter: key, block: block, offset: was.start);
    final chapters = _readable(book);
    final at = chapters.indexWhere((c) => c.key == key);
    for (final chapter in at < 0 ? chapters : chapters.skip(at)) {
      if (!_counts.containsKey(chapter.key)) continue;
      final its = await _matchesOf(chapter);
      if (_stale(turn)) return;
      final next = chapter.key == key
          ? its.indexWhere((m) => !_isBefore(m, from))
          : its.isEmpty
          ? -1
          : 0;
      if (next < 0) continue;
      _moveTo(its[next], next);
      return;
    }
    _start(place());
  }

  static bool _isBefore(TextMatch match, BookPlace place) {
    final (_, block) = match.id as (String, int);
    return block < place.block ||
        (block == place.block && match.start < place.offset);
  }

  /// The matches in [chapter], from its text as it is now.
  Future<List<TextMatch>> _matchesOf(ReaderChapter chapter) async {
    final pattern = _pattern;
    final text = await load(chapter);
    if (pattern == null || text == null) return const [];
    final result = [
      for (final (index, block) in text.blocks.indexed)
        if (block is ReaderTextBlock)
          for (final (ordinal, match)
              in pattern.allMatches(block.text.plain).indexed)
            TextMatch(
              id: (chapter.key, index),
              textIndex: index,
              start: match.start,
              ordinal: ordinal,
            ),
    ];
    // It may have changed since it was counted.
    if (identical(pattern, _pattern) && _isOpen) {
      _total += result.length - (_counts[chapter.key] ?? 0);
      if (result.isEmpty) {
        _counts.remove(chapter.key);
      } else {
        _counts[chapter.key] = result.length;
      }
    }
    return result;
  }

  /// Which of its chapter's matches the current one is.
  int _inChapter = 0;

  void _moveTo(TextMatch match, int inChapter, {bool show = false}) {
    _current = match;
    _inChapter = inChapter;
    _count();
    notifyListeners();
    if (show) this.show();
  }

  /// Counts the matches up to the current one.
  void _count() {
    final match = _current;
    final book = this.book();
    if (match == null || book == null) {
      _index = -1;
      return;
    }
    final (key, _) = match.id as (String, int);
    var before = 0;
    for (final chapter in book.chapters) {
      if (chapter.key == key) break;
      before += _counts[chapter.key] ?? 0;
    }
    _index = before + _inChapter;
  }

  /// Goes on [by] one, after the steps asked for before it and once every
  /// chapter is looked through.
  void _go(int by) {
    final turn = _turn;
    _stepping = _stepping.then((_) async {
      await _done;
      if (!_stale(turn)) await _goNow(turn, by);
    });
  }

  Future<void> _goNow(int turn, int by) async {
    final match = _current;
    final book = this.book();
    if (match == null || book == null) return;
    final chapters = _readable(book);
    final (key, _) = match.id as (String, int);
    var at = chapters.indexWhere((c) => c.key == key);
    if (at < 0) at = 0;
    // Its own chapter comes once more at the end, for a book with no match in
    // another.
    for (var i = 0; i <= chapters.length; i++) {
      final chapter = chapters[(at + i * by) % chapters.length];
      if (!_counts.containsKey(chapter.key)) continue;
      final its = await _matchesOf(chapter);
      if (_stale(turn)) return;
      if (its.isEmpty) continue;
      final next = i == 0
          ? _inChapter + by
          : by > 0
          ? 0
          : its.length - 1;
      if (next < 0 || next >= its.length) continue;
      _moveTo(its[next], next, show: true);
      return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _again?.cancel();
    super.dispose();
  }
}

/// The matches as the search bar needs them: how many there are, of which
/// only the one gone to is known.
class _Matches extends ListBase<TextMatch> {
  _Matches(this.length, this._current, this._index);

  @override
  final int length;
  final TextMatch? _current;
  final int _index;

  @override
  set length(int _) => throw UnsupportedError('The matches are only counted.');

  @override
  TextMatch operator [](int index) => index == _index
      ? _current!
      : throw UnsupportedError('The matches are only counted.');

  @override
  void operator []=(int index, TextMatch value) =>
      throw UnsupportedError('The matches are only counted.');
}
