import 'dart:convert';

import '../../../core/database/app_database.dart';

/// How far the reader is in a book, as the library chat says it.
enum ReadingState {
  notStarted('not started'),
  reading('reading'),

  /// At the last chapter there is, of a story that goes on.
  caughtUp('caught up'),
  finished('finished');

  const ReadingState(this.label);

  final String label;
}

/// A book in the reader's library, as the chat is told of it.
class LibraryBook {
  const LibraryBook({
    required this.id,
    required this.title,
    this.code,
    this.englishTitle,
    this.series,
    this.shelves = const [],
    this.reading = ReadingState.notStarted,
  });

  final String id;

  /// The original title.
  final String title;

  /// The title the reader sees in the app, when it differs.
  final String? englishTitle;

  /// Where a web novel is from: `narou:n1234ab`. Null for a book file.
  final String? code;

  /// The series it belongs to, when that holds other books too.
  final String? series;

  /// The names of the shelves its series is on.
  final List<String> shelves;
  final ReadingState reading;

  /// One line for the model, after the book's name in the chat (`b3`).
  String describe() {
    final english = englishTitle?.trim() ?? '';
    return [
      [
        ?code,
        '「$title」',
        if (english.isNotEmpty && english != title) '($english)',
      ].join(' '),
      if (series != null) 'series: $series',
      if (shelves.isNotEmpty) 'shelves: ${shelves.join(', ')}',
      if (reading != ReadingState.notStarted) reading.label,
    ].join('; ');
  }
}

/// The short names books go by in one chat: `b1`, `b2`… in the order the
/// chat heard of them. A book keeps its name for as long as the chat lasts.
class BookNames {
  final List<String> _ids = [];

  /// [bookId]'s name, given to it now if it has none.
  String of(String bookId) {
    var at = _ids.indexOf(bookId);
    if (at < 0) {
      at = _ids.length;
      _ids.add(bookId);
    }
    return 'b${at + 1}';
  }

  /// The book called [name], or null.
  String? idOf(Object? name) {
    final n = int.tryParse('${name ?? ''}'.trim().replaceFirst('b', ''));
    return n == null || n < 1 || n > _ids.length ? null : _ids[n - 1];
  }

  void clear() => _ids.clear();

  List<String> toJson() => List.of(_ids);

  void restore(Object? json) {
    _ids
      ..clear()
      ..addAll([for (final id in json as List? ?? const []) '$id']);
  }
}

/// The index of the chapter [book] was read to, or null when it wasn't.
int? readingChapter(Book book) {
  final raw = book.readingPlace;
  if (raw == null || raw.isEmpty) return null;
  try {
    final index = (jsonDecode(raw) as Map)['chapterIndex'];
    return index is num ? index.toInt() : null;
  } catch (_) {
    return null;
  }
}

/// How far [book], with [stored] chapters here, is read. [read] says it
/// was read at some time, for a place that names no chapter.
ReadingState readingStateOf(
  Book book, {
  required int stored,
  bool read = false,
}) {
  final at = readingChapter(book);
  if (at == null) {
    return read ? ReadingState.reading : ReadingState.notStarted;
  }
  final chapters = [
    stored,
    book.totalChapters ?? 0,
  ].reduce((a, b) => a > b ? a : b);
  if (chapters == 0 || at < chapters - 1) return ReadingState.reading;
  return book.storyStatus == 'ongoing' || book.storyStatus == 'on hiatus'
      ? ReadingState.caughtUp
      : ReadingState.finished;
}
