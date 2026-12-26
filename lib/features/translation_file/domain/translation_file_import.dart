import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/text/furigana.dart';
import '../../../core/language/languages.dart';
import '../../books/data/book_image_store.dart';
import '../../input/domain/web_novel_source_refill.dart';
import 'translation_file.dart';

/// What to do where a paragraph is translated both here and in the file.
enum MergeChoice {
  /// Paragraphs not translated here take the file's; the rest stay.
  fill,

  /// The file's translation wherever it has one.
  file,

  /// The chapters here stay as they are.
  keep,
}

/// What importing a file into a book that is already here would do.
class MergePreview {
  const MergePreview({
    this.newChapters = 0,
    this.fills = 0,
    this.differing = 0,
    this.differingChapters = 0,
    this.newTerms = 0,
    this.differingTerms = 0,
    this.changedLines = const [],
    this.unplacedChapters = const [],
    this.newTitles = 0,
  });

  /// Chapters the book here doesn't have, added after its last.
  final int newChapters;

  /// Paragraphs translated in the file and not here.
  final int fills;

  /// Paragraphs translated differently, and in how many chapters.
  final int differing;
  final int differingChapters;

  /// Glossary terms to add, and those with another translation here.
  final int newTerms;
  final int differingTerms;

  /// Translated lines of the file whose original is another here, as
  /// `Chapter 3: 朝が来た。`; they are left out.
  final List<String> changedLines;

  /// Titles of chapters that belong before the ones here and can't be put
  /// there.
  final List<String> unplacedChapters;

  /// Book details and chapter titles missing here.
  final int newTitles;

  bool get isEmpty =>
      newChapters + fills + differing + newTerms + newTitles == 0;
}

/// What an import did.
class MergeResult {
  const MergeResult({
    required this.chapters,
    required this.paragraphs,
    required this.terms,
  });

  final int chapters;
  final int paragraphs;
  final int terms;
}

/// Paragraphs of a chapter here and in the file that are the same lines of
/// the original.
class _Span {
  const _Span(this.rows, this.lines);

  final List<ParagraphRow?> rows;
  final List<FileLine> lines;

  bool get inFile => lines.any((l) => l.translation.isNotEmpty);
  bool get here => rows.any((r) => r != null && r.translation.isNotEmpty);
  bool get same {
    for (final (i, line) in lines.indexed) {
      final row = rows[i];
      if (row == null ||
          row.translation != line.translation ||
          row.joined != line.joined) {
        return false;
      }
    }
    return true;
  }
}

typedef _ChapterDiff = ({
  List<_Span> fills,
  List<_Span> differing,
  List<String> changed,
});

/// Brings a translation file into the library: a new book, or what it adds
/// to one that is here.
class TranslationFileImport {
  TranslationFileImport(this.db, this.images);

  final AppDatabase db;
  final BookImageStore images;

  /// Makes [file]'s book, in series [projectId] or one of its own.
  Future<Book> create(TranslationFile file, {int? projectId}) async {
    final book = file.book;
    String? text(String key) => book[key] as String?;
    String? list(String key) =>
        book[key] == null ? null : jsonEncode(book[key]);
    DateTime? date(String key) => book[key] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(book[key] as int);
    final now = DateTime.now();
    // The bytes first: a row always has its picture.
    final pictures = await images.keepFilePictures(file.bookId, file.pictures);
    await db.transaction(() async {
      var series = projectId;
      if (series == null) {
        final name = (file.seriesName ?? '').trim();
        series = await db.projectsDao.createProject(
          name.isEmpty ? file.title : name,
        );
        await db.projectsDao.setHonorifics(series, file.honorifics);
      }
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: file.bookId,
              title: text('title')!,
              author: Value(text('author')),
              language: text('language') ?? Languages.unknown,
              translatedTitle: Value(text('translated_title')),
              translatedAuthor: Value(text('translated_author')),
              inputStyle: Value(text('input_style')),
              synopsis: Value(text('synopsis')),
              tags: Value(list('tags')),
              translatedSynopsis: Value(text('translated_synopsis')),
              translatedTags: Value(list('translated_tags')),
              totalChapters: Value(book['total_chapters'] as int?),
              storyStatus: Value(text('story_status')),
              coverUrl: Value(text('cover_url')),
              coverPicture: Value(text('cover_picture')),
              sourceUrl: Value(text('source_url')),
              storyStartedAt: Value(date('story_started_at')),
              latestChapterAt: Value(date('latest_chapter_at')),
              imagesStoredAt: Value(now),
              createdAt: now,
              lastAccessedAt: now,
              projectId: Value(series),
            ),
          );
      await images.addRows(pictures);
      for (final chapter in file.chapters) {
        await _addChapter(file.bookId, chapter, chapter.index);
      }
      await _addTerms(file, series);
    });
    return (await db.booksDao.getBook(file.bookId))!;
  }

  /// What importing [file] into the same book here would change.
  Future<MergePreview> preview(TranslationFile file) async {
    final book = (await db.booksDao.getBook(file.bookId))!;
    final chapters = await db.chaptersDao.getChaptersByBook(book.id);
    final rows = await db.paragraphsDao.rowsOfBook(book.id);
    final match = _matchChapters(chapters, file.chapters);
    var fills = 0;
    var differing = 0;
    var differingChapters = 0;
    var titles = _missingDetails(book, file).length;
    final changed = <String>[];
    for (final (chapter, own) in match.both) {
      final diff = _diff(own, rows[own.id] ?? const [], chapter);
      fills += diff.fills.length;
      differing += diff.differing.length;
      if (diff.differing.isNotEmpty) differingChapters++;
      changed.addAll([
        for (final line in diff.changed)
          'Chapter ${own.chapterIndex + 1}: ${Furigana.strip(line)}',
      ]);
      if (own.translatedTitle.isEmpty && chapter.translatedTitle.isNotEmpty) {
        titles++;
      }
    }
    final terms = await _termsHere(book.projectId);
    return MergePreview(
      newChapters: match.added.length,
      fills: fills,
      differing: differing,
      differingChapters: differingChapters,
      newTerms: _newTerms(file, terms).length,
      differingTerms: [
        for (final term in file.glossary)
          if (terms[term.term.trim()] case final here?
              when here != term.translation.trim())
            term,
      ].length,
      changedLines: changed,
      unplacedChapters: [for (final c in match.unplaced) c.title],
      newTitles: titles,
    );
  }

  /// Brings [file] into the same book here. Worked out again from what is
  /// stored now, so nothing written since the preview is lost.
  Future<MergeResult> merge(TranslationFile file, MergeChoice choice) async {
    final pictures = await images.keepFilePictures(file.bookId, file.pictures);
    return db.transaction(() async {
      final book = await db.booksDao.getBook(file.bookId);
      if (book == null) {
        throw const TranslationFileException('The book is gone.');
      }
      final chapters = await db.chaptersDao.getChaptersByBook(book.id);
      final match = _matchChapters(chapters, file.chapters);
      var written = 0;
      if (choice != MergeChoice.keep) {
        for (final (chapter, own) in match.both) {
          written += await _mergeChapter(own, chapter, choice);
        }
      }
      for (final (:chapter, :index) in match.added) {
        await _addChapter(book.id, chapter, index);
      }
      final details = _missingDetails(book, file);
      if (details.isNotEmpty) {
        await (db.update(db.books)..where((b) => b.id.equals(book.id))).write(
          RawValuesInsertable(details),
        );
      }
      final here = {
        for (final image in await (db.select(
          db.bookImages,
        )..where((i) => i.bookId.equals(book.id))).get())
          image.path,
      };
      await images.addRows([
        for (final row in pictures)
          if (!here.contains(row.path.value)) row,
      ]);
      return MergeResult(
        chapters: match.added.length,
        paragraphs: written,
        terms: await _addTerms(file, book.projectId),
      );
    });
  }

  /// Pairs the file's chapters with those here: by their page on the site
  /// for a web novel, else by their place. The ones not here can only go
  /// after the last one that is.
  static ({
    List<(FileChapter, Chapter)> both,
    List<({FileChapter chapter, int index})> added,
    List<FileChapter> unplaced,
  })
  _matchChapters(List<Chapter> here, List<FileChapter> file) {
    final byUrl = {
      for (final c in here)
        if (c.sourceUrl != null) c.sourceUrl!: c,
    };
    final byIndex = {for (final c in here) c.chapterIndex: c};
    final both = <(FileChapter, Chapter)>[];
    final rest = <FileChapter>[];
    var last = -1;
    for (final (i, chapter) in file.indexed) {
      final placed = byIndex[chapter.index];
      final own =
          byUrl[chapter.sourceUrl] ??
          // Without a page to go by on one side, its place and title.
          (placed != null &&
                  (chapter.sourceUrl == null || placed.sourceUrl == null) &&
                  (chapter.sourceUrl == null && placed.sourceUrl == null ||
                      placed.title == chapter.title)
              ? placed
              : null);
      if (own == null) {
        rest.add(chapter);
      } else {
        both.add((chapter, own));
        last = i;
      }
    }
    final after = here.isEmpty
        ? file
        : last < 0
        ? const <FileChapter>[]
        : file.skip(last + 1).toList();
    // Chapters here past the last shared one: the file's would go between.
    final ends = here.isEmpty || last >= 0 && both.last.$2.id == here.last.id;
    var next = here.isEmpty ? 0 : here.last.chapterIndex + 1;
    final added = [
      if (ends)
        for (final chapter in after)
          (chapter: chapter, index: here.isEmpty ? chapter.index : next++),
    ];
    final adding = {for (final a in added) a.chapter};
    return (
      both: both,
      added: added,
      unplaced: [
        for (final chapter in rest)
          if (!adding.contains(chapter)) chapter,
      ],
    );
  }

  static String _bare(String text) =>
      Furigana.strip(text).replaceAll(RegExp(r'[\s　]'), '');

  /// The lines of [chapter] beside [rows], its chapter here, compared by
  /// the original.
  static _ChapterDiff _diff(
    Chapter own,
    List<ParagraphRow> rows,
    FileChapter chapter,
  ) {
    final lines = chapter.lines;
    final here = _withMissing(own, rows, chapter) ?? rows;
    final at = _align(
      [
        for (final (i, row) in here.indexed)
          _bare(row?.source ?? lines[i].source),
      ],
      [for (final line in lines) _bare(line.source)],
    );
    final fills = <_Span>[];
    final differing = <_Span>[];
    final changed = <String>[];
    int headAfter(int i) {
      do {
        i++;
      } while (i < lines.length && lines[i].joined);
      return i;
    }

    for (var start = 0; start < lines.length;) {
      var end = headAfter(start);
      final first = at[start];
      var whole = first != null && !(here[first]?.joined ?? false);
      // Lines joined on one side and not the other are taken together.
      for (var i = start; whole && i < end; i++) {
        if (at[i] != first! + i - start) {
          whole = false;
        } else if (i == end - 1) {
          final next = at[i]! + 1;
          if (next < here.length && (here[next]?.joined ?? false)) {
            if (end < lines.length) {
              end = headAfter(end);
            } else {
              whole = false;
            }
          }
        }
      }
      final part = lines.sublist(start, end);
      if (part.any((l) => l.translation.isNotEmpty)) {
        if (!whole) {
          changed.add(part.first.source);
        } else {
          final span = _Span(here.sublist(first!, first + end - start), part);
          if (!span.same) (span.here ? differing : fills).add(span);
        }
      }
      start = end;
    }
    return (fills: fills, differing: differing, changed: changed);
  }

  /// [rows] with an empty place for each line of the original that isn't on
  /// this device, when [chapter] has them all: a synced web novel keeps
  /// its untranslated Japanese on the device that imported it. Null when
  /// nothing is missing, or it can't be told where.
  static List<ParagraphRow?>? _withMissing(
    Chapter own,
    List<ParagraphRow> rows,
    FileChapter chapter,
  ) {
    final count = own.paragraphCount;
    if (count != null && rows.length >= count || !chapter.isComplete) {
      return null;
    }
    final places = WebNovelSourceRefill.placesIn(
      [for (final row in rows) row.source],
      [for (final line in chapter.lines) line.source],
      at: [for (final row in rows) row.position],
    );
    if (places == null) return null;
    final out = List<ParagraphRow?>.filled(chapter.lines.length, null);
    for (final (i, row) in rows.indexed) {
      out[places[i]] = row;
    }
    return out;
  }

  /// For each of [lines], which of [here] is the same line, in order: the
  /// longest run of lines both have.
  static List<int?> _align(List<String> here, List<String> lines) {
    final out = List<int?>.filled(lines.length, null);
    var head = 0;
    while (head < here.length &&
        head < lines.length &&
        here[head] == lines[head]) {
      out[head] = head;
      head++;
    }
    var tail = 0;
    while (tail < here.length - head &&
        tail < lines.length - head &&
        here[here.length - 1 - tail] == lines[lines.length - 1 - tail]) {
      out[lines.length - 1 - tail] = here.length - 1 - tail;
      tail++;
    }
    final a = here.sublist(head, here.length - tail);
    final b = lines.sublist(head, lines.length - tail);
    if (a.isEmpty || b.isEmpty) return out;
    if (a.length * b.length > 4000000) {
      // Two texts this long and this different: each line's next place is
      // near enough, and needs no table of every pair.
      for (var j = 0, from = 0; j < b.length; j++) {
        final i = a.indexOf(b[j], from);
        if (i < 0) continue;
        out[head + j] = head + i;
        from = i + 1;
      }
      return out;
    }
    final width = b.length + 1;
    final best = Uint32List((a.length + 1) * width);
    for (var i = a.length - 1; i >= 0; i--) {
      for (var j = b.length - 1; j >= 0; j--) {
        final down = best[(i + 1) * width + j];
        final right = best[i * width + j + 1];
        best[i * width + j] = a[i] == b[j]
            ? best[(i + 1) * width + j + 1] + 1
            : down > right
            ? down
            : right;
      }
    }
    for (var i = 0, j = 0; i < a.length && j < b.length;) {
      if (a[i] == b[j]) {
        out[head + j++] = head + i++;
      } else if (best[(i + 1) * width + j] >= best[i * width + j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return out;
  }

  Future<int> _mergeChapter(
    Chapter own,
    FileChapter chapter,
    MergeChoice choice,
  ) async {
    var rows = await db.paragraphsDao.rowsOf(own.id);
    if (_withMissing(own, rows, chapter) != null) {
      await db.paragraphsDao.renumber({
        for (final (i, place) in WebNovelSourceRefill.placesIn(
          [for (final row in rows) row.source],
          [for (final line in chapter.lines) line.source],
          at: [for (final row in rows) row.position],
        )!.indexed)
          if (rows[i].position != place) rows[i].id: place,
      });
      await db.paragraphsDao.insertLines(own.id, [
        for (final line in chapter.lines)
          (text: line.source, gapBefore: line.gap),
      ]);
      rows = await db.paragraphsDao.rowsOf(own.id);
      own = (await db.chaptersDao.getChapter(own.id))!;
    }
    final diff = _diff(own, rows, chapter);
    final spans = [
      ...diff.fills,
      if (choice == MergeChoice.file) ...diff.differing,
    ];
    await _writeLines({
      for (final span in spans)
        for (final (i, line) in span.lines.indexed) span.rows[i]!.id: line,
    });
    final title = chapter.translatedTitle;
    if (title.isNotEmpty &&
        title != own.translatedTitle &&
        (own.translatedTitle.isEmpty || choice == MergeChoice.file)) {
      await db.chaptersDao.updateTranslatedTitle(
        own.id,
        title,
        byHand: chapter.titleByHand,
      );
    }
    return spans.length;
  }

  /// Gives rows, by id, the translation, notes and summary of [lines].
  Future<void> _writeLines(Map<int, FileLine> lines) async {
    if (lines.isEmpty) return;
    await db.paragraphsDao.saveTranslations({
      for (final MapEntry(:key, :value) in lines.entries)
        key: value.translation,
    });
    await db.paragraphsDao.saveJoined({
      for (final MapEntry(:key, :value) in lines.entries) key: value.joined,
    });
    await db.paragraphsDao.replaceNotes({
      for (final MapEntry(:key, :value) in lines.entries)
        key: [for (final note in value.notes) _note(note)],
    });
    for (final MapEntry(:key, :value) in lines.entries) {
      if (value.summary != null) {
        await db.summariesDao.setLine(
          key,
          value.summary,
          outdated: value.summaryOutdated,
        );
      }
    }
  }

  static ParagraphNotesCompanion _note(Map<String, dynamic> note) =>
      ParagraphNotesCompanion(
        code: Value('${note['code'] ?? ''}'),
        severity: Value('${note['severity'] ?? 'info'}'),
        origin: Value('${note['origin'] ?? ''}'),
        message: Value('${note['message'] ?? ''}'),
        quote: Value(note['quote'] as String?),
        suggestion: Value(note['suggestion'] as String?),
      );

  Future<void> _addChapter(
    String bookId,
    FileChapter chapter,
    int index,
  ) async {
    final id = await db
        .into(db.chapters)
        .insert(
          ChaptersCompanion.insert(
            bookId: bookId,
            chapterIndex: index,
            title: chapter.title,
            translatedTitle: chapter.translatedTitle,
            titleByHand: Value(chapter.titleByHand),
            suggestedTitle: Value(chapter.suggestedTitle),
            htmlPrefix: chapter.htmlPrefix,
            htmlSuffix: chapter.htmlSuffix,
            sourceHref: chapter.sourceHref,
            originalFilename: Value(chapter.originalFilename),
            imageRefs: chapter.imageRefs,
            sourceUrl: Value(chapter.sourceUrl),
            siteNumber: Value(chapter.siteNumber),
            paragraphCount: Value(chapter.lineCount ?? chapter.lines.length),
          ),
        );
    await db.batch((b) {
      b.insertAll(db.paragraphs, [
        for (final line in chapter.lines)
          ParagraphsCompanion.insert(
            chapterId: id,
            position: line.at,
            source: line.source,
            translation: Value(line.translation),
            gapBefore: Value(line.gap),
            joined: Value(line.joined),
          ),
      ]);
    });
    if (!chapter.lines.any((l) => l.notes.isNotEmpty || l.summary != null)) {
      return;
    }
    final byPlace = {for (final line in chapter.lines) line.at: line};
    for (final row in await db.paragraphsDao.rowsOf(id)) {
      final line = byPlace[row.position]!;
      if (line.notes.isNotEmpty) {
        await db.paragraphsDao.replaceNotes({
          row.id: [for (final note in line.notes) _note(note)],
        });
      }
      if (line.summary != null) {
        await db.summariesDao.setLine(
          row.id,
          line.summary,
          outdated: line.summaryOutdated,
        );
      }
    }
  }

  Future<Map<String, String>> _termsHere(int? projectId) async => {
    for (final entry in await db.glossaryDao.getProjectUserEntries(projectId))
      entry.term.trim(): entry.preferredEn.trim(),
  };

  static List<FileTerm> _newTerms(
    TranslationFile file,
    Map<String, String> here,
  ) {
    final seen = {...here.keys};
    return [
      for (final term in file.glossary)
        if (seen.add(term.term.trim())) term,
    ];
  }

  /// Adds the terms the series doesn't have; its own stay as they are.
  Future<int> _addTerms(TranslationFile file, int? projectId) async {
    final terms = _newTerms(file, await _termsHere(projectId));
    await db.glossaryDao.batchInsertEntries([
      for (final term in terms)
        GlossaryEntriesCompanion.insert(
          term: term.term,
          preferredEn: term.translation,
          notes: Value(term.notes),
          reading: Value(term.reading),
          gender: Value(term.gender),
          priority: Value(term.priority),
          aliases: term.aliases,
          updatedAt: DateTime.now(),
          projectId: Value(projectId),
        ),
    ]);
    return terms.length;
  }

  /// The book's titles and details that are empty here and not in the
  /// file, by column. The translated synopsis and tags only fit the
  /// original they were made from.
  static Map<String, Expression> _missingDetails(
    Book book,
    TranslationFile file,
  ) {
    String? text(String key) {
      final value = file.book[key];
      final text = value is List ? jsonEncode(value) : value as String?;
      return (text ?? '').trim().isEmpty ? null : text;
    }

    bool empty(String? here) => (here ?? '').trim().isEmpty;
    final synopsis = book.synopsis ?? text('synopsis');
    final tags = book.tags ?? text('tags');
    return {
      for (final (key, here) in [
        ('translated_title', book.translatedTitle),
        ('translated_author', book.translatedAuthor),
        ('synopsis', book.synopsis),
        ('tags', book.tags),
        if (synopsis == text('synopsis'))
          ('translated_synopsis', book.translatedSynopsis),
        if (tags == text('tags')) ('translated_tags', book.translatedTags),
      ])
        if (empty(here))
          if (text(key) case final value?) key: Variable<String>(value),
    };
  }
}
