import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart' as db;
import '../../../core/database/daos/paragraphs_dao.dart';
import '../../../core/database/daos/summaries_dao.dart';
import '../../../core/language/book_languages.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/language/languages.dart';
import '../../../core/text/furigana.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../../glossary/data/models/glossary.dart';
import '../../paragraphs/data/chapter_texts.dart';
import '../../paragraphs/data/paragraph_search.dart';
import '../../paragraphs/data/save_request.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/run/batch_planner.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import '../../translation/domain/services/request_translator.dart';
import '../../translation/domain/services/translation_engine.dart';
import '../../translation/domain/session/translation_context_settings.dart';
import '../../translation/domain/session/translation_session.dart';
import 'paragraph_join.dart';
import 'review_chapter.dart';
import 'misalignment.dart';
import 'passage_retranslator.dart';
import 'translation_checks.dart';
import 'translation_edit.dart';
import 'translation_issue.dart';
import 'translation_shift.dart';

export 'review_chapter.dart';
export 'translation_edit.dart';

/// A chapter as it was before it was translated again, for Undo.
typedef ChapterBefore = ({OpenChapter chapter, List<SummaryLine> summary});

/// Reads, edits and checks the translated chapters.
class ReviewRepository {
  ReviewRepository({
    required this.database,
    this.isChapterBusy,
    this.targetLanguage,
  });

  final db.AppDatabase database;

  /// The app's translation language right now; English when not given.
  final String Function()? targetLanguage;

  /// Whether a translation run still has the chapter to translate. Such a
  /// chapter is not changed here, since the run would overwrite the change,
  /// or the change the run's answer.
  final bool Function(String bookId, int chapterIndex)? isChapterBusy;

  /// The languages [bookId] is translated between.
  Future<LanguagePair> languages(String bookId) => languagesOfBook(
    database,
    bookId,
    targetLanguage?.call() ?? Languages.english,
  );

  /// The chapter, for changing it.
  Future<OpenChapter> _writable(String bookId, int chapterIndex) {
    if (isChapterBusy?.call(bookId, chapterIndex) ?? false) {
      throw ChapterBusyException(chapterIndex);
    }
    return chapter(bookId, chapterIndex);
  }

  /// The book's chapters in order, without their text.
  Future<List<ReviewChapter>> chapters(String bookId) async =>
      _listed(bookId, await database.paragraphsDao.countsOf(bookId));

  /// [chapters], again whenever one of them changes.
  Stream<List<ReviewChapter>> watchChapters(String bookId) => database
      .paragraphsDao
      .watchCounts(bookId)
      .asyncMap((counts) => _listed(bookId, counts));

  Future<List<ReviewChapter>> _listed(
    String bookId,
    List<ChapterCounts> counts,
  ) async {
    final issues = <int, List<TranslationIssue>>{};
    for (final (:chapterIndex, :position, :note)
        in await database.paragraphsDao.placedNotesOf(bookId)) {
      (issues[chapterIndex] ??= []).add(
        issueFrom(note, ChapterText.aliasFor(chapterIndex, position + 1)),
      );
    }
    return [
      for (final c in counts)
        if (c.paragraphs > 0)
          ReviewChapter(
            chapterId: c.chapterId,
            chapterIndex: c.chapterIndex,
            title: c.shownTitle,
            suggestedTitle: c.suggestedTitle,
            paragraphCount: c.paragraphs,
            translatedCount: c.translated,
            allIssues: issues[c.chapterIndex] ?? const [],
          ),
    ];
  }

  /// The chapters at [indices] with their text, in order; those with none
  /// are left out.
  Future<List<OpenChapter>> openChapters(
    String bookId,
    Set<int> indices,
  ) async => [
    for (final text in await database.chapterTexts(bookId, only: indices))
      if (text.paragraphs.isNotEmpty)
        OpenChapter(text, await database.issuesOf(text)),
  ];

  /// The paragraphs to translate again: those named by [aliases], or without
  /// them those with a note of one of [kinds], in the chapter at
  /// [onlyChapter] or anywhere. Only the chapters they are in are read.
  Future<List<PassageTarget>> passagesToRedo(
    String bookId, {
    Set<String> kinds = PassageFlagKind.all,
    int? onlyChapter,
    Set<String>? aliases,
  }) async {
    final indices = aliases != null
        ? {
            for (final alias in aliases)
              ?ChapterText.parseAlias(alias)?.chapterIndex,
          }
        : {
            for (final (:chapterIndex, position: _, :note)
                in await database.paragraphsDao.placedNotesOf(bookId))
              if (kinds.contains(note.code)) chapterIndex,
          };
    if (onlyChapter != null) indices.removeWhere((i) => i != onlyChapter);
    return flaggedPassages(
      await openChapters(bookId, indices),
      kinds: kinds,
      aliases: aliases,
    );
  }

  /// The paragraphs with [words] in the translation or the original, without
  /// reading the book's text.
  Future<List<FoundParagraph>> find(
    String bookId,
    String words, {
    bool inTranslation = true,
    bool inSource = true,
    int? chapterIndex,
  }) => database.findParagraphs(
    bookId,
    words,
    inTranslation: inTranslation,
    inSource: inSource,
    chapterIndex: chapterIndex,
  );

  /// The chapter at [chapterIndex] with its text.
  Future<OpenChapter> chapter(String bookId, int chapterIndex) async {
    final text = await database.chapterTextAt(bookId, chapterIndex);
    if (text == null) {
      throw ArgumentError('There is no chapter ${chapterIndex + 1}.');
    }
    return OpenChapter(text, await database.issuesOf(text));
  }

  /// [chapter], again whenever it changes; null once it is gone.
  Stream<OpenChapter?> watchChapter(String bookId, int chapterIndex) =>
      database.paragraphsDao.watchText().asyncMap((_) async {
        final text = await database.chapterTextAt(bookId, chapterIndex);
        return text == null
            ? null
            : OpenChapter(text, await database.issuesOf(text));
      });

  /// The book's original and translated titles, with what the story is
  /// about, translated where it is.
  Future<BookTitles> bookTitles(String bookId) async {
    final book = await database.booksDao.getBook(bookId);
    if (book == null) throw ArgumentError('The book is gone.');
    final synopsis = (book.translatedSynopsis ?? '').trim();
    return BookTitles(
      original: book.title,
      translated: (book.translatedTitle ?? '').trim(),
      synopsis: synopsis.isEmpty ? (book.synopsis ?? '').trim() : synopsis,
      tags: book.translatedTagList.isEmpty
          ? book.tagList
          : book.translatedTagList,
    );
  }

  /// Every chapter of the book in order with how much of it is translated,
  /// also those with no text here.
  Future<List<ChapterCounts>> chapterTitles(String bookId) =>
      database.paragraphsDao.countsOf(bookId);

  /// The line of [chapterTitles] for the chapter at [chapterIndex].
  Future<ChapterCounts?> chapterTitle(String bookId, int chapterIndex) =>
      database.paragraphsDao.countsAt(bookId, chapterIndex);

  /// Sets the translated title of chapter [number], counted from 1, by
  /// hand; an empty [title] shows the original again. Returns the title
  /// before.
  Future<String> setChapterTitle(
    String bookId,
    int number,
    String title,
  ) async {
    final chapter = await database.chaptersDao.getChapterByBookAndIndex(
      bookId,
      number - 1,
    );
    if (chapter == null) throw ArgumentError('There is no chapter $number.');
    await database.chaptersDao.setTranslatedTitleByHand(chapter.id, title);
    return chapter.translatedTitle;
  }

  /// Sets the book's translated title by hand; an empty [title] shows the
  /// original again.
  Future<void> setBookTitle(String bookId, String title) =>
      database.booksDao.setTranslatedTitle(bookId, title);

  /// The edits of the book that can be undone, oldest first.
  Stream<List<TranslationEdit>> watchEdits(String bookId) => database
      .paragraphsDao
      .watchEdits(bookId)
      .map((rows) => [for (final row in rows) ?_editOf(row)]);

  static TranslationEdit? _editOf(db.TranslationEditRow row) =>
      TranslationEdit.decode(
        id: row.id,
        description: row.description,
        changes: row.changes,
        turnId: row.turnId,
      );

  /// Replaces the translations of paragraphs [from] to [to] of a chapter
  /// with [lines], one for each. A line break in a line starts another
  /// paragraph on the page.
  ///
  /// The edit is applied to the chapter as it is when saving, so edits to
  /// other paragraphs made in the meantime are kept. [expectedBefore] holds
  /// the text the edit was written against, by paragraph number; when one
  /// of those paragraphs reads differently now, the edit is refused with a
  /// [StaleEditException] rather than overwriting the newer text. Throws
  /// [ArgumentError] for an edit that does not fit the chapter.
  ///
  /// [summaries] are summary lines the edit puts right along with the
  /// text, by paragraph number; an empty one goes. [byHand] says the user
  /// typed it: the summary line around it may be wrong then, and is marked.
  Future<TranslationEdit> replaceParagraphs({
    required String bookId,
    required int chapterIndex,
    required int from,
    required int to,
    required List<String> lines,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    Map<int, String> summaries = const {},
    bool byHand = false,
    String? turnId,
    String? description,
  }) => _change(
    bookId,
    chapterIndex,
    glossary,
    (current) {
      _requireUnchanged(current.document, expectedBefore);
      return replaced(current.document, from, to, lines);
    },
    summaries: summaries,
    byHand: byHand,
    turnId: turnId,
    description: description ?? 'Edited ${rangeLabel(chapterIndex, from, to)}',
  );

  /// Replaces single paragraphs of a chapter, by number, in one save. Like
  /// [replaceParagraphs], it keeps other paragraphs' newer text and refuses
  /// when a paragraph in [expectedBefore] reads differently now.
  Future<TranslationEdit> replaceLines({
    required String bookId,
    required int chapterIndex,
    required Map<int, String> lines,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    bool byHand = false,
    String? turnId,
    String? description,
  }) => _change(
    bookId,
    chapterIndex,
    glossary,
    (current) {
      _requireUnchanged(current.document, expectedBefore);
      var updated = current.document;
      for (final MapEntry(key: number, value: line) in lines.entries) {
        updated = replaced(updated, number, number, [line]);
      }
      return updated;
    },
    byHand: byHand,
    turnId: turnId,
    description: description ?? 'Edited ${lines.length} paragraph(s)',
  );

  /// The summary of the chapter in row [chapterId], and again whenever it
  /// changes.
  Stream<List<SummaryLine>> watchSummary(int chapterId) =>
      database.summariesDao.watchChapter(chapterId);

  /// The summary lines of the chapter in row [chapterId], in order.
  Future<List<SummaryLine>> summaryOf(int chapterId) =>
      database.summariesDao.linesOfChapter(chapterId);

  /// The summary lines of the whole book, in order.
  Future<List<SummaryLine>> summaries(String bookId) =>
      database.summariesDao.linesOf(bookId);

  /// Sets the summary line on paragraph [number], or takes it away when
  /// [text] is empty. Setting it as it is says it is still right.
  Future<TranslationEdit> setSummary({
    required String bookId,
    required int chapterIndex,
    required int number,
    required String text,
    String? turnId,
  }) => _change(
    bookId,
    chapterIndex,
    const [],
    (current) => current.document,
    summaries: {number: text},
    turnId: turnId,
    description:
        'Changed the summary at ${ChapterText.aliasFor(chapterIndex, number)}',
  );

  /// "c12.3" or "c12.3–c12.5".
  static String rangeLabel(int chapterIndex, int from, int to) => from == to
      ? ChapterText.aliasFor(chapterIndex, from)
      : '${ChapterText.aliasFor(chapterIndex, from)}–'
            '${ChapterText.aliasFor(chapterIndex, to)}';

  /// [text] with the translations of paragraphs [from] to [to] replaced by
  /// [lines]. Throws [ArgumentError] when they don't fit: every paragraph
  /// of the range needs its own line, unchanged ones too.
  static ChapterText replaced(
    ChapterText text,
    int from,
    int to,
    List<String> lines,
  ) {
    final range = to < from ? const <ChapterParagraph>[] : text.range(from, to);
    if (range.isEmpty || text.indexOf(from) < 0 || text.indexOf(to) < 0) {
      throw ArgumentError(
        'Paragraphs $from..$to are outside chapter ${text.number} '
        '(1..${text.paragraphs.lastOrNull?.lastNumber ?? 0}).',
      );
    }
    if (lines.length != range.length) {
      final one = range.length == 1;
      throw ArgumentError(
        '${one ? 'Paragraph $from is 1 paragraph' : 'Paragraphs $from–$to are ${range.length} paragraphs'}, '
        'so lines needs exactly ${range.length} entr${one ? 'y' : 'ies'}, '
        'one per paragraph in order; you gave ${lines.length}. Copy the '
        'paragraphs you do not change as they are, narrow the range, or '
        'make one call per paragraph.',
      );
    }
    final cleaned = [for (final line in lines) tidied(line)];
    if (cleaned.any((line) => line.isEmpty)) {
      throw ArgumentError('A paragraph cannot be empty.');
    }
    final byId = {for (final (i, p) in range.indexed) p.id: cleaned[i]};
    return text.withParagraphs([
      for (final p in text.paragraphs)
        byId.containsKey(p.id) ? p.withTranslation(byId[p.id]) : p,
    ]);
  }

  /// [line] without blank lines and space at the ends of its lines.
  static String tidied(String line) => [
    for (final part in line.split('\n'))
      if (part.trim().isNotEmpty) part.trim(),
  ].join('\n');

  /// Makes paragraph [number] and the one after it one paragraph, with one
  /// translation. Returns its alias.
  Future<String> joinParagraphs({
    required String bookId,
    required int chapterIndex,
    required int number,
    required List<GlossaryEntry> glossary,
  }) async {
    final alias = ChapterText.aliasFor(chapterIndex, number);
    await _change(bookId, chapterIndex, glossary, (current) {
      final all = current.document.paragraphs;
      final at = current.document.indexOf(number);
      if (at < 0 || at + 1 >= all.length) {
        throw ArgumentError(
          '$alias is the last paragraph of its chapter, so it cannot be '
          'joined with the next one.',
        );
      }
      final (first, second) = (all[at], all[at + 1]);
      final translation = ParagraphJoins.joinTranslation(
        first.translation,
        second.translation,
      );
      return current.document.withParagraphs([
        ...all.take(at),
        ChapterParagraph(
          chapterIndex: chapterIndex,
          rows: [...first.rows, ...second.rows],
          translation: translation.isEmpty ? null : translation,
        ),
        ...all.skip(at + 2),
      ]);
    }, description: 'Joined $alias with the next paragraph');
    return alias;
  }

  /// Splits joined paragraph [number] into the original's lines again.
  /// Right after it was joined it goes back to what it was; later its
  /// translation is divided near where the original is
  /// ([divideTranslation]), which is a guess the user may have to correct.
  /// Returns the aliases of the paragraphs it became and whether it was a
  /// guess.
  Future<({List<String> aliases, bool guessed})> splitParagraph({
    required String bookId,
    required int chapterIndex,
    required int number,
    required List<GlossaryEntry> glossary,
  }) async {
    final before = await _writable(bookId, chapterIndex);
    final p = before.document.paragraph(number);
    final alias = ChapterText.aliasFor(chapterIndex, number);
    if (p == null || !p.isJoined) {
      throw ArgumentError('$alias is one line of the original.');
    }
    final numbers = {for (final row in p.rows) row.position + 1};

    final join = await _joinStillThere(bookId, p);
    if (join != null) {
      await undo(bookId, join, glossary);
    } else {
      await _change(bookId, chapterIndex, glossary, (current) {
        final now = current.document.paragraph(number);
        if (now == null || !now.isJoined) {
          throw StaleEditException('$alias was split meanwhile.');
        }
        final pieces = now.translation == null
            ? null
            : divideTranslation(now.translation!, [
                for (final row in now.rows) Furigana.strip(row.source),
              ]);
        return current.document.withParagraphs([
          for (final other in current.document.paragraphs)
            if (other.id != now.id)
              other
            else
              for (final (i, row) in now.rows.indexed)
                ChapterParagraph(
                  chapterIndex: chapterIndex,
                  rows: [row],
                  translation: pieces?[i],
                ),
        ]);
      }, description: 'Split $alias');
    }
    final after = await chapter(bookId, chapterIndex);
    return (
      aliases: [
        for (final q in after.document.paragraphs)
          if (numbers.contains(q.number)) q.alias,
      ],
      guessed: join == null && p.isTranslated,
    );
  }

  /// Joins paragraphs [from] to [to] into one, or with [join] false takes
  /// joined paragraph [from] apart, with the translation written for it:
  /// one of [lines] for each paragraph there is afterwards. See
  /// [joinedInto] and [splitInto].
  Future<TranslationEdit> regroup({
    required String bookId,
    required int chapterIndex,
    required bool join,
    required int from,
    required int to,
    required List<String> lines,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    String? turnId,
  }) => _change(
    bookId,
    chapterIndex,
    glossary,
    (current) {
      _requireUnchanged(current.document, expectedBefore);
      return join
          ? joinedInto(current.document, from: from, to: to, line: lines.single)
          : splitInto(current.document, number: from, lines: lines);
    },
    turnId: turnId,
    description: join
        ? 'Joined ${rangeLabel(chapterIndex, from, to)}'
        : 'Split ${ChapterText.aliasFor(chapterIndex, from)}',
  );

  /// The edit that joined [p], when [p] still reads as it left it.
  Future<TranslationEdit?> _joinStillThere(
    String bookId,
    ChapterParagraph p,
  ) async {
    final ids = {for (final row in p.rows) row.id};
    for (final row in (await database.paragraphsDao.editsOf(bookId)).reversed) {
      final edit = _editOf(row);
      if (edit == null || !edit.rows.any((r) => ids.contains(r.id))) continue;
      final joined = edit.rows.any((r) => !r.joinedBefore && r.joinedAfter);
      return joined &&
              edit.rows.every((r) => ids.contains(r.id)) &&
              edit.rows.every(
                (r) => r.after == (r.id == p.id ? p.translation ?? '' : ''),
              )
          ? edit
          : null;
    }
    return null;
  }

  /// The move that would put right translations of [text] that stand one
  /// paragraph off from paragraph [from] on, or null when they don't.
  Future<Misalignment?> misalignmentFrom(
    String bookId,
    ChapterText text,
    int from,
    List<GlossaryEntry> glossary,
  ) async => Misalignment.find(
    text.paragraphs,
    glossary: glossary,
    languages: await languages(bookId),
  ).where((m) => m.from == from).firstOrNull;

  /// Moves the translations of paragraphs [from] to [to] (the chapter's
  /// last when null) one paragraph down or up, with their notes: for a
  /// chapter where the model skipped a paragraph, or split one, and
  /// everything after it is one off. See [shiftTranslations].
  Future<TranslationEdit> shift({
    required String bookId,
    required int chapterIndex,
    required int from,
    int? to,
    required bool down,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    String? turnId,
  }) {
    final moves = <int, int>{};
    return _change(
      bookId,
      chapterIndex,
      glossary,
      (current) {
        _requireUnchanged(current.document, expectedBefore);
        final shifted = shiftTranslations(
          current.document,
          from: from,
          to: to,
          down: down,
        );
        moves.addAll(shifted.moves);
        return shifted.text;
      },
      moves: moves,
      turnId: turnId,
      description:
          'Moved translations ${down ? 'down' : 'up'} from '
          '${ChapterText.aliasFor(chapterIndex, from)}',
    );
  }

  /// Puts back the text from before [edit]. Edits to other paragraphs made
  /// since are kept; refuses when one of [edit]'s paragraphs was changed
  /// again, so a later edit is never silently lost. Either way the edit is
  /// gone from the history.
  Future<void> undo(
    String bookId,
    TranslationEdit edit,
    List<GlossaryEntry> glossary,
  ) async {
    final id = edit.id;
    if (id == null) return;
    try {
      await _change(
        bookId,
        edit.chapterIndex,
        glossary,
        (current) {
          final stored = {
            for (final p in current.document.paragraphs)
              for (final row in p.rows)
                row.id: _RowState(
                  row,
                  row.id == p.id ? p.translation ?? '' : '',
                  row.id != p.id,
                ),
          };
          for (final change in edit.rows) {
            final now = stored[change.id];
            if (now == null ||
                now.translation != change.after ||
                now.joined != change.joinedAfter) {
              final name = now == null
                  ? 'A paragraph'
                  : ChapterText.aliasFor(
                      edit.chapterIndex,
                      now.row.position + 1,
                    );
              throw StaleEditException(
                '$name was changed again after this edit, so the edit cannot '
                'be undone on its own.',
              );
            }
            stored[change.id] = _RowState(
              now.row,
              change.before,
              change.joinedBefore,
            );
          }
          return current.document.withParagraphs(
            _paragraphsOf(edit.chapterIndex, stored.values),
          );
        },
        moves: {
          for (final MapEntry(:key, :value) in edit.moves.entries) value: key,
        },
        restore: edit.summaries,
      );
    } on StaleEditException {
      await database.paragraphsDao.deleteEdit(id);
      rethrow;
    }
    await database.paragraphsDao.deleteEdit(id);
  }

  static List<ChapterParagraph> _paragraphsOf(
    int chapterIndex,
    Iterable<_RowState> rows,
  ) {
    final result = <ChapterParagraph>[];
    for (final row in rows) {
      if (row.joined && result.isNotEmpty) {
        final first = result.removeLast();
        result.add(
          ChapterParagraph(
            chapterIndex: chapterIndex,
            rows: [...first.rows, row.row],
            translation: first.translation,
          ),
        );
      } else {
        result.add(
          ChapterParagraph(
            chapterIndex: chapterIndex,
            rows: [row.row],
            translation: row.translation.isEmpty ? null : row.translation,
          ),
        );
      }
    }
    return result;
  }

  /// Runs the automatic checks again and stores the result, keeping
  /// issues that came from a review or a note.
  Future<List<TranslationIssue>> recheck(
    String bookId,
    int chapterIndex,
    List<GlossaryEntry> glossary,
  ) async {
    final pair = await languages(bookId);
    return database.transaction(() async {
      final current = await _writable(bookId, chapterIndex);
      if (!current.hasText) return current.issues;
      final issues = _checked(
        current.document,
        current.allIssues,
        glossary,
        pair,
      );
      await database.saveIssues(current.document.paragraphs, issues);
      return TranslationIssue.visible(issues);
    });
  }

  /// [issues] with those from the checks worked out anew. What a run noted
  /// on paragraphs that are still not translated stays.
  static List<TranslationIssue> _checked(
    ChapterText text,
    List<TranslationIssue> issues,
    List<GlossaryEntry> glossary,
    LanguagePair languages,
  ) {
    final open = {
      for (final p in text.paragraphs)
        if (!p.isTranslated) p.alias,
    };
    return TranslationChecks.merge(issues, [
      ...TranslationEngine.checkParagraphs(
        text.paragraphs,
        glossary: glossary,
        languages: languages,
      ),
      for (final issue in issues)
        if (issue.origin == IssueOrigin.check && open.contains(issue.alias))
          issue,
    ]);
  }

  Future<void> addIssue(
    String bookId,
    int chapterIndex,
    TranslationIssue issue,
  ) => updateIssues(bookId, chapterIndex, (issues) => [...issues, issue]);

  /// Rewrites the issues of a chapter with [update].
  Future<void> updateIssues(
    String bookId,
    int chapterIndex,
    List<TranslationIssue> Function(List<TranslationIssue> issues) update,
  ) => database.transaction(() async {
    final current = await _writable(bookId, chapterIndex);
    await database.saveIssues(
      current.document.paragraphs,
      update(current.allIssues),
    );
  });

  /// Removes the issues [test] picks.
  Future<void> dismissIssues(
    String bookId,
    int chapterIndex,
    bool Function(TranslationIssue issue) test,
  ) => updateIssues(
    bookId,
    chapterIndex,
    (issues) => issues.where((i) => !test(i)).toList(),
  );

  /// Hides the check issue [issue] for good: it is removed now and kept
  /// out when the checks run again, until the paragraph is translated anew.
  Future<void> ignoreIssue(
    String bookId,
    int chapterIndex,
    TranslationIssue issue,
  ) {
    final marker = TranslationIssue.ignoring(issue);
    return updateIssues(
      bookId,
      chapterIndex,
      (issues) => [
        for (final i in issues)
          if (i.origin != IssueOrigin.check || i.ignoreKey != marker.ignoreKey)
            i,
        marker,
      ],
    );
  }

  /// How the chapters [chapterIndices] are now, to be given to
  /// [rememberTranslated] once they are translated again. One with no
  /// translation yet has nothing to undo and is left out.
  Future<List<ChapterBefore>> beforeTranslation(
    String bookId,
    Iterable<int> chapterIndices,
  ) async => [
    for (final index in chapterIndices)
      if (await chapter(bookId, index) case final now when now.hasText)
        (
          chapter: now,
          summary: await database.summariesDao.linesOfChapter(
            now.document.chapterId,
          ),
        ),
  ];

  /// Lets Undo take back what translating did to a chapter that was as
  /// [before]: all of it, or with [onlyMissing] what it still lacked.
  Future<void> rememberTranslated(
    String bookId,
    ChapterBefore before, {
    required bool onlyMissing,
    String? turnId,
  }) async {
    final document = before.chapter.document;
    final index = before.chapter.chapterIndex;
    final after = await chapter(bookId, index);
    final rows = _changes(document, after.document);
    if (rows.isEmpty) return;
    await _remember(
      bookId,
      TranslationEdit(
        chapterIndex: index,
        rows: rows,
        summaries: SummaryChange.between(
          before.summary,
          await database.summariesDao.linesOfChapter(document.chapterId),
        ),
        description: onlyMissing
            ? 'Translated the rest of chapter ${index + 1}'
            : 'Translated chapter ${index + 1} again',
        turnId: turnId,
      ),
    );
  }

  /// Translates a chapter again and saves the result with its checks, or
  /// with [onlyMissing] only what is not translated yet. A long chapter
  /// takes several requests. What the model gives no translation for keeps
  /// the one it has.
  Future<OpenChapter> retranslate({
    required String bookId,
    required int chapterIndex,
    required AIService aiService,
    required List<GlossaryEntry> glossary,
    required TranslationContextSettings settings,
    bool onlyMissing = false,
    String? turnId,
    CancelToken? cancelToken,
  }) async {
    await _writable(bookId, chapterIndex);
    final before = (await beforeTranslation(bookId, [
      chapterIndex,
    ])).firstOrNull;
    final pair = await languages(bookId);
    final measure = await batchMeasureForBook(
      database,
      bookId,
      settings: settings,
      targetLanguage: pair.target.code,
    );
    final batches = BatchPlanner(measure).plan(
      await database.paragraphsDao.planLines(bookId),
      chosen: {chapterIndex},
      again: {if (!onlyMissing) chapterIndex},
    );
    final translator = RequestTranslator(
      aiService: aiService,
      db: database,
      conversation: TranslationSessionService.chapterKind,
    );
    await translator.startOver(bookId);
    String? failure;
    var translated = false;
    try {
      for (final batch in batches) {
        final request = await translator.requestFor(batch);
        if (request == null) continue;
        final output = await translator.translate(
          request,
          bookId: bookId,
          glossary: glossary,
          settings: settings,
          languages: pair,
          cancelToken: cancelToken,
        );
        await database.saveRequest(output);
        failure ??= output.failure;
        translated =
            translated ||
            output.translated.isNotEmpty ||
            request.nothingToTranslate;
      }
    } finally {
      await translator.startOver(bookId);
      if (before != null) {
        await rememberTranslated(
          bookId,
          before,
          onlyMissing: onlyMissing,
          turnId: turnId,
        );
      }
    }
    if (!translated && batches.isNotEmpty) {
      throw StateError(
        'The model gave no usable answer for chapter ${chapterIndex + 1}.'
        '${failure == null ? '' : ' $failure'}',
      );
    }
    return chapter(bookId, chapterIndex);
  }

  /// Reads the chapter, makes [change] to it, checks it again and saves
  /// what changed with an entry in the history, all in one transaction, so
  /// independent edits apply one after the other. Without a [description]
  /// the history gets no entry (an undo).
  ///
  /// With [moves], filled while [change] runs, notes go from row to row.
  /// [summaries] and [byHand] are as in [replaceParagraphs]; [restore] are
  /// changes to the summary to take back.
  Future<TranslationEdit> _change(
    String bookId,
    int chapterIndex,
    List<GlossaryEntry> glossary,
    ChapterText Function(OpenChapter current) change, {
    Map<int, int> moves = const {},
    Map<int, String> summaries = const {},
    bool byHand = false,
    List<SummaryChange> restore = const [],
    String? description,
    String? turnId,
  }) async {
    final pair = await languages(bookId);
    return database.transaction(() async {
      final current = await _writable(bookId, chapterIndex);
      final updated = change(current);
      final rows = _changes(current.document, updated);
      final edit = TranslationEdit(
        chapterIndex: chapterIndex,
        rows: rows,
        summaries: await _changeSummary(
          current.document,
          summaries: summaries,
          edited: byHand ? {for (final row in rows) row.id} : const {},
          restore: restore,
        ),
        moves: {...moves},
        description: description ?? '',
        turnId: turnId,
      );
      if (rows.isEmpty) {
        return edit.summaries.isEmpty || description == null
            ? edit
            : _remember(bookId, edit);
      }
      await database.paragraphsDao.saveTranslations({
        for (final row in rows)
          if (row.before != row.after) row.id: row.after,
      });
      await database.paragraphsDao.saveJoined({
        for (final row in rows)
          if (row.joinedBefore != row.joinedAfter) row.id: row.joinedAfter,
      });
      final kept = moves.isEmpty
          ? _withoutAnswered(current, updated)
          : [
              for (final issue in current.allIssues)
                if (issue.origin != IssueOrigin.check) issue,
            ];
      await database.saveIssues(
        updated.paragraphs,
        _checked(
          updated,
          [
            for (final issue in kept)
              _placed(issue, current.document, updated, moves),
          ],
          glossary,
          pair,
        ),
      );
      return description == null ? edit : _remember(bookId, edit);
    });
  }

  /// Sets the lines of [summaries] (by paragraph number), takes back
  /// [restore], and marks the lines around the paragraph rows [edited] by
  /// hand as maybe not right any more. Returns what changed.
  Future<List<SummaryChange>> _changeSummary(
    ChapterText text, {
    required Map<int, String> summaries,
    required Set<int> edited,
    required List<SummaryChange> restore,
  }) async {
    if (summaries.isEmpty && edited.isEmpty && restore.isEmpty) return const [];
    final dao = database.summariesDao;
    final before = await dao.linesOfChapter(text.chapterId);
    final byRow = {for (final line in before) line.rowId: line};
    for (final change in restore) {
      // One changed again since stays.
      final now = byRow[change.id];
      if (now?.text != change.after ||
          (now?.outdated ?? false) != change.outdatedAfter) {
        continue;
      }
      await dao.setLine(
        change.id,
        change.before,
        outdated: change.outdatedBefore,
      );
    }
    for (final MapEntry(key: number, value: line) in summaries.entries) {
      final p = text.paragraph(number);
      if (p == null) {
        throw ArgumentError(
          '${ChapterText.aliasFor(text.chapterIndex, number)} is not a '
          'paragraph of chapter ${text.number}.',
        );
      }
      // A line may be on any of the lines joined into the paragraph.
      await dao.replace(
        [for (final row in p.rows) row.id],
        {if (line.trim().isNotEmpty) p.id: line},
      );
    }
    for (final id in edited) {
      final number = text.byRow(id)?.number;
      if (number == null || before.isEmpty) continue;
      // A line tells what happens from its paragraph on.
      final line =
          before.where((l) => l.number <= number).lastOrNull ?? before.first;
      if (line.outdated) continue;
      await dao.setLine(line.rowId, line.text, outdated: true);
    }
    return SummaryChange.between(
      before,
      await dao.linesOfChapter(text.chapterId),
    );
  }

  Future<TranslationEdit> _remember(String bookId, TranslationEdit edit) async {
    final id = await database.paragraphsDao.addEdit(
      bookId: bookId,
      description: edit.description,
      changes: edit.encodeChanges(),
      turnId: edit.turnId,
    );
    return TranslationEdit(
      id: id,
      chapterIndex: edit.chapterIndex,
      rows: edit.rows,
      summaries: edit.summaries,
      moves: edit.moves,
      description: edit.description,
      turnId: edit.turnId,
    );
  }

  /// The rows that differ between [before] and [after].
  static List<RowChange> _changes(ChapterText before, ChapterText after) {
    Map<int, (String, bool)> of(ChapterText text) => {
      for (final p in text.paragraphs)
        for (final row in p.rows)
          row.id: (row.id == p.id ? p.translation ?? '' : '', row.id != p.id),
    };
    final old = of(before);
    return [
      for (final MapEntry(key: id, value: (text, joined)) in of(after).entries)
        if (old[id] case (
          final oldText,
          final oldJoined,
        ) when oldText != text || oldJoined != joined)
          RowChange(
            id: id,
            before: oldText,
            after: text,
            joinedBefore: oldJoined,
            joinedAfter: joined,
          ),
    ];
  }

  /// [issue] on the paragraph that holds its text now: where [moves] says,
  /// or the one its line was joined into.
  static TranslationIssue _placed(
    TranslationIssue issue,
    ChapterText before,
    ChapterText after,
    Map<int, int> moves,
  ) {
    final named = issue.alias == null
        ? null
        : ChapterText.parseAlias(issue.alias!);
    final was = named == null ? null : before.paragraph(named.number);
    if (was == null) return issue;
    final now = after.byRow(moves[was.id] ?? was.id);
    return now == null || now.alias == issue.alias
        ? issue
        : issue.at(now.alias);
  }

  /// Throws when a paragraph in [expected] no longer reads as given.
  static void _requireUnchanged(
    ChapterText current,
    Map<int, String?>? expected,
  ) {
    if (expected == null) return;
    for (final MapEntry(key: number, value: text) in expected.entries) {
      final p = current.paragraph(number);
      if (p == null) continue;
      if ((p.translation?.trim() ?? '') != (text?.trim() ?? '')) {
        throw StaleEditException(
          '${p.alias} was changed by another edit after this one was made, '
          'so it was left as it is. Make the change again on the new text.',
        );
      }
    }
  }

  /// The chapter's issues less those [updated] answers: reading flags and
  /// review notes on paragraphs whose translation it changes (whoever fixed
  /// it, the note was about the old wording), and suggestions it has taken
  /// (the paragraph now reads as suggested).
  static List<TranslationIssue> _withoutAnswered(
    OpenChapter current,
    ChapterText updated,
  ) {
    final before = {
      for (final p in current.document.paragraphs) p.alias: p.translation,
    };
    final after = {
      for (final p in updated.paragraphs) p.alias: p.translation?.trim(),
    };
    final changed = {
      for (final p in updated.paragraphs)
        if (before[p.alias] != p.translation) p.alias,
    };
    bool answered(TranslationIssue issue) {
      if (issue.code == readerFlagCode || issue.origin == IssueOrigin.review) {
        if (changed.contains(issue.alias)) return true;
      }
      final suggestion = issue.suggestion?.trim();
      return issue.alias != null &&
          suggestion != null &&
          suggestion.isNotEmpty &&
          after[issue.alias] == suggestion;
    }

    return [
      for (final issue in current.allIssues)
        if (!answered(issue)) issue,
    ];
  }
}

/// A line of the original with what an undo puts back beside it.
class _RowState {
  const _RowState(this.row, this.translation, this.joined);

  final SourceRow row;
  final String translation;
  final bool joined;
}
