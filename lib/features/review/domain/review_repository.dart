import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart' as db;
import '../../../core/language/book_languages.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/language/languages.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import '../../translation/domain/services/translation_engine.dart';
import '../../translation/domain/session/translation_context_settings.dart';
import '../../translation/domain/session/translation_session.dart';
import 'batch_document.dart';
import 'paragraph_join.dart';
import 'translation_checks.dart';
import 'translation_issue.dart';

/// A stored batch as the review screen and the editor see it.
class ReviewBatch {
  ReviewBatch(this.row, {List<String>? chapterTitles})
    : _chapterTitles = chapterTitles,
      document = BatchDocument.decode(
        batchIndex: row.batchIndex,
        sourceJson: row.sourceMarkdown,
        translatedJson: row.translatedMarkdown,
      ),
      allIssues = TranslationIssue.decodeList(row.issues) {
    issues = TranslationIssue.visible(allIssues);
  }

  final db.TranslationBatch row;
  final BatchDocument document;

  /// The chapters' titles as the chapter list shows them (translated where
  /// they are), or null to use the original titles saved with the batch.
  final List<String>? _chapterTitles;

  /// Every stored issue, including hidden ignore markers.
  final List<TranslationIssue> allIssues;

  /// The issues to show and act on.
  late final List<TranslationIssue> issues;

  int get batchIndex => row.batchIndex;
  int get revision => row.revision;
  String get status => row.reviewStatus;

  /// Translated before the app kept Markdown: it can be read in the
  /// export but not edited by paragraph until it is translated again.
  bool get isLegacy => row.isTranslated && row.translatedMarkdown == '[]';
  bool get hasText => row.translatedMarkdown != '[]';

  String get label {
    final titles = _chapterTitles ?? _titles(row.chapterTitles);
    if (row.batchType == 'metadata') return 'Book details';
    return titles.isEmpty
        ? 'Batch ${row.batchIndex}'
        : 'Batch ${row.batchIndex} · ${titles.join(', ')}';
  }

  static List<String> _titles(String json) {
    final match = RegExp(r'"((?:[^"\\]|\\.)*)"').allMatches(json);
    return [for (final m in match) m.group(1)!];
  }
}

/// A book's original title and its English one (empty when not set).
class BookTitles {
  const BookTitles({required this.original, required this.translated});

  final String original;
  final String translated;
}

/// One chapter's titles, for the assistant.
class ChapterTitles {
  ChapterTitles({
    required this.index,
    required this.original,
    required this.translated,
  });

  /// The chapter's place in the book, from 0.
  final int index;
  final String original;

  /// The English title, or empty when the chapter has none yet.
  final String translated;

  /// The batches holding the chapter's text.
  final List<int> batches = [];

  /// The chapter's number in the book, from 1.
  int get number => index + 1;
}

/// One applied change to a batch's translation, kept so it can be undone.
class TranslationEdit {
  TranslationEdit({
    required this.batchIndex,
    required this.before,
    required this.after,
    required this.description,
    this.turnId,
  });

  final int batchIndex;
  final List<String?> before;
  final List<String?> after;
  final String description;

  /// The chat turn that made the edit, so a whole turn can be undone.
  final String? turnId;
}

class StaleEditException implements Exception {
  StaleEditException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Thrown when a batch would be changed while a translation run is still
/// to translate it.
class BatchBusyException implements Exception {
  BatchBusyException(this.batchIndex);
  final int batchIndex;
  @override
  String toString() =>
      'Batch $batchIndex is being translated right now. It can be edited '
      'once the run has translated it.';
}

/// Reads, edits and checks stored batches.
class ReviewRepository {
  ReviewRepository({
    required this.database,
    this.isBatchBusy,
    this.targetLanguage,
  });

  final db.AppDatabase database;

  /// The app's translation language right now; English when not given.
  final String Function()? targetLanguage;

  /// The languages [bookId] is translated between.
  Future<LanguagePair> languages(String bookId) => languagesOfBook(
    database,
    bookId,
    targetLanguage?.call() ?? Languages.english,
  );

  /// Whether a translation run still has [batchIndex] of [bookId] to
  /// translate. Such a batch is not changed here, since the run would
  /// overwrite the change, or the change the run's answer.
  final bool Function(String bookId, int batchIndex)? isBatchBusy;

  /// The batch, for changing it.
  Future<ReviewBatch> _writable(String bookId, int batchIndex) {
    if (isBatchBusy?.call(bookId, batchIndex) ?? false) {
      throw BatchBusyException(batchIndex);
    }
    return batch(bookId, batchIndex);
  }

  Future<List<ReviewBatch>> batches(String bookId) async => _withTitles(
    await database.batchesDao.getBatchesByBook(bookId),
    await database.chapterBatchJunctionDao.getChapterTitlesByBatch(bookId),
  );

  /// The book's batches, again whenever one of them or a chapter title
  /// changes.
  Stream<List<ReviewBatch>> watchBatches(String bookId) => database
      .chapterBatchJunctionDao
      .watchChapterTitlesByBatch(bookId)
      .asyncMap(
        (titles) async => _withTitles(
          await database.batchesDao.getBatchesByBook(bookId),
          titles,
        ),
      );

  static List<ReviewBatch> _withTitles(
    List<db.TranslationBatch> rows,
    Map<int, List<String>> titles,
  ) => [
    for (final r in rows)
      if (r.batchType != 'metadata')
        ReviewBatch(r, chapterTitles: titles[r.id]),
  ];

  /// The book's original and English titles.
  Future<BookTitles> bookTitles(String bookId) async {
    final book = await database.booksDao.getBook(bookId);
    if (book == null) throw ArgumentError('The book is gone.');
    return BookTitles(
      original: book.title,
      translated: (book.translatedTitle ?? '').trim(),
    );
  }

  /// Every chapter of the book in order, with its original and English
  /// titles and the batches that hold it.
  Future<List<ChapterTitles>> chapterTitles(String bookId) async {
    final rows = await database.chapterBatchJunctionDao.getBatchOutline(
      bookId,
    );
    final byIndex = <int, ChapterTitles>{};
    for (final r in rows) {
      final index = r.chapterIndex;
      if (index == null || r.batchType == 'metadata') continue;
      final chapter = byIndex[index] ??= ChapterTitles(
        index: index,
        original: r.title,
        translated: r.translatedTitle.trim(),
      );
      if (!chapter.batches.contains(r.batchIndex)) {
        chapter.batches.add(r.batchIndex);
      }
    }
    return byIndex.values.toList()..sort((a, b) => a.index - b.index);
  }

  /// Sets the English title of chapter [number] (as [ChapterTitles.number]
  /// counts) by hand; an empty [title] shows the original again. Returns
  /// the title before.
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

  /// Sets the book's English title by hand; an empty [title] shows the
  /// original again.
  Future<void> setBookTitle(String bookId, String title) =>
      database.booksDao.setTranslatedTitle(bookId, title);

  Future<ReviewBatch> batch(String bookId, int batchIndex) async {
    final row = await database.batchesDao.getBatchByBookAndIndex(
      bookId,
      batchIndex,
    );
    if (row == null || row.batchType == 'metadata') {
      throw ArgumentError('There is no batch $batchIndex.');
    }
    final titles = await database.chapterBatchJunctionDao
        .getChapterTitlesByBatch(bookId);
    return ReviewBatch(row, chapterTitles: titles[row.id]);
  }

  /// Replaces paragraphs [from]..[to] of a batch with [lines].
  ///
  /// The edit is applied to the batch as it is when saving, so edits to
  /// other paragraphs made in the meantime are kept. [expectedBefore] holds
  /// the text the edit was written against, by paragraph number; when one
  /// of those paragraphs reads differently now, the edit is refused with a
  /// [StaleEditException] rather than overwriting the newer text. Throws
  /// [ArgumentError] for an edit that does not fit the batch.
  Future<TranslationEdit> replaceParagraphs({
    required String bookId,
    required int batchIndex,
    required int from,
    required int to,
    required List<String> lines,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    String? turnId,
    String? description,
  }) async {
    final (current, updated) = await _change(bookId, batchIndex, glossary, (
      current,
    ) {
      _requireEditable(current);
      _requireUnchanged(current, expectedBefore);
      return current.document.replaceParagraphs(from, to, lines);
    });
    return TranslationEdit(
      batchIndex: batchIndex,
      before: current.document.translatedPages,
      after: updated.translatedPages,
      description:
          description ??
          (from == to
              ? 'Edited ${BatchDocument.aliasFor(batchIndex, from)}'
              : 'Edited ${BatchDocument.aliasFor(batchIndex, from)}–'
                    '${BatchDocument.aliasFor(batchIndex, to)}'),
      turnId: turnId,
    );
  }

  /// Replaces single paragraphs of a batch, by number, in one save. Like
  /// [replaceParagraphs], it keeps other paragraphs' newer text and refuses
  /// when a paragraph in [expectedBefore] reads differently now.
  Future<TranslationEdit> replaceLines({
    required String bookId,
    required int batchIndex,
    required Map<int, String> lines,
    required List<GlossaryEntry> glossary,
    Map<int, String?>? expectedBefore,
    String? turnId,
    String? description,
  }) async {
    final (current, updated) = await _change(bookId, batchIndex, glossary, (
      current,
    ) {
      _requireEditable(current);
      _requireUnchanged(current, expectedBefore);
      var updated = current.document;
      for (final MapEntry(key: number, value: line) in lines.entries) {
        updated = updated.replaceParagraphs(number, number, [line]);
      }
      return updated;
    });
    return TranslationEdit(
      batchIndex: batchIndex,
      before: current.document.translatedPages,
      after: updated.translatedPages,
      description: description ?? 'Edited ${lines.length} paragraph(s)',
      turnId: turnId,
    );
  }

  /// Makes paragraph [number] and the one after it one paragraph, in the
  /// Japanese and the English (see [joinWithNext]). Returns the joined
  /// paragraph's alias. Later paragraphs move up by one, with their notes.
  Future<String> joinParagraphs({
    required String bookId,
    required int batchIndex,
    required int number,
    required List<GlossaryEntry> glossary,
  }) async {
    final joined = await _saveParagraphs(
      bookId,
      batchIndex,
      glossary,
      (current) => joinWithNext(
        originalText: current.row.originalText,
        document: current.document,
        issues: current.allIssues,
        number: number,
      ),
    );
    return joined.alias;
  }

  /// Splits joined paragraph [number] into the original's lines again (see
  /// [splitJoined]). Returns the aliases of the paragraphs it became. Later
  /// paragraphs move down, with their notes.
  Future<List<String>> splitParagraph({
    required String bookId,
    required int batchIndex,
    required int number,
    required List<GlossaryEntry> glossary,
    JoinedHalves? halves,
  }) async {
    final split = await _saveParagraphs(
      bookId,
      batchIndex,
      glossary,
      (current) => splitJoined(
        originalText: current.row.originalText,
        document: current.document,
        issues: current.allIssues,
        number: number,
        halves: halves,
      ),
    );
    return [
      for (var i = 0; i < split.count; i++)
        BatchDocument.aliasFor(batchIndex, number + i),
    ];
  }

  /// Saves the batch as [change] makes it from its latest text, checked
  /// again. Tries again when the batch is saved by something else meanwhile.
  Future<JoinedBatch> _saveParagraphs(
    String bookId,
    int batchIndex,
    List<GlossaryEntry> glossary,
    JoinedBatch Function(ReviewBatch current) change,
  ) async {
    for (var attempt = 1; ; attempt++) {
      final current = await _writable(bookId, batchIndex);
      _requireEditable(current);
      final joined = change(current);
      final document = joined.document;
      final issues = TranslationChecks.merge(
        joined.issues,
        TranslationEngine.checkDocument(
          document,
          glossary: glossary,
          languages: await languages(bookId),
        ),
      );
      final saved = await database.batchesDao.saveJoinedParagraphs(
        current.row.id,
        expectedRevision: current.revision,
        originalText: joined.originalText,
        sourceMarkdown: BatchDocument.encodePages(document.sourcePages),
        translatedText: TranslationEngine.renderBatch(
          PreparedBatch.splitBatchPages(joined.originalText),
          document.translatedPages,
        ),
        translatedMarkdown: BatchDocument.encodePages(
          document.translatedPages,
        ),
        reviewStatus: ReviewStatus.fromIssues(issues),
        issues: TranslationIssue.encodeList(issues),
        isTranslated: !issues.any((i) => i.severity == IssueSeverity.error),
      );
      if (saved) return joined;
      if (attempt >= 5) {
        throw StaleEditException(
          'Batch $batchIndex kept changing while saving. Try again.',
        );
      }
    }
  }

  /// Puts back the text from before [edit], for the paragraphs [edit]
  /// changed. Edits to other paragraphs made since are kept; refuses when
  /// one of [edit]'s paragraphs was changed again, so a later edit is never
  /// silently lost.
  Future<void> undo(
    String bookId,
    TranslationEdit edit,
    List<GlossaryEntry> glossary,
  ) async {
    await _change(bookId, edit.batchIndex, glossary, (current) {
      final now = current.document;
      BatchDocument doc(List<String?> pages) => BatchDocument(
        batchIndex: edit.batchIndex,
        sourcePages: now.sourcePages,
        translatedPages: pages,
      );
      final before = doc(edit.before).paragraphs;
      final after = doc(edit.after).paragraphs;
      final latest = now.paragraphs;
      final lines = <int, String>{};
      var byParagraph =
          before.length == after.length && after.length == latest.length;
      for (var i = 0; byParagraph && i < after.length; i++) {
        final was = before[i].translation?.trim() ?? '';
        if (was == (after[i].translation?.trim() ?? '')) continue;
        if (was.isEmpty || was.contains('\n')) byParagraph = false;
        lines[i + 1] = was;
      }
      if (!byParagraph) {
        // Paragraphs don't line up: only the whole edit can be put back.
        if (!_samePages(now.translatedPages, edit.after)) {
          throw StaleEditException(
            'Batch ${edit.batchIndex} was changed again after this edit, so '
            'it cannot be undone on its own.',
          );
        }
        return doc(edit.before);
      }
      var updated = now;
      for (final MapEntry(key: number, value: line) in lines.entries) {
        if ((latest[number - 1].translation?.trim() ?? '') !=
            (after[number - 1].translation?.trim() ?? '')) {
          throw StaleEditException(
            '${latest[number - 1].alias} was changed again after this edit, '
            'so the edit cannot be undone on its own.',
          );
        }
        updated = updated.replaceParagraphs(number, number, [line]);
      }
      return updated;
    });
  }

  /// Runs the automatic checks again and stores the result, keeping
  /// issues that came from a review or a note.
  Future<List<TranslationIssue>> recheck(
    String bookId,
    int batchIndex,
    List<GlossaryEntry> glossary,
  ) async {
    final current = await _writable(bookId, batchIndex);
    if (!current.hasText) return current.issues;
    final issues = TranslationChecks.merge(
      current.allIssues,
      TranslationEngine.checkDocument(
        current.document,
        glossary: glossary,
        languages: await languages(bookId),
      ),
    );
    await database.batchesDao.saveReview(
      current.row.id,
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
    );
    return TranslationIssue.visible(issues);
  }

  Future<void> addIssue(
    String bookId,
    int batchIndex,
    TranslationIssue issue,
  ) async {
    final current = await _writable(bookId, batchIndex);
    final issues = [...current.allIssues, issue];
    await database.batchesDao.saveReview(
      current.row.id,
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
    );
  }

  /// Rewrites the issues of a batch with [update].
  Future<void> updateIssues(
    String bookId,
    int batchIndex,
    List<TranslationIssue> Function(List<TranslationIssue> issues) update,
  ) async {
    final current = await _writable(bookId, batchIndex);
    final issues = update(current.allIssues);
    await database.batchesDao.saveReview(
      current.row.id,
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
    );
  }

  /// Removes issues by their position in the batch's issue list.
  Future<void> dismissIssues(
    String bookId,
    int batchIndex,
    bool Function(TranslationIssue issue) test,
  ) async {
    final current = await _writable(bookId, batchIndex);
    final issues = current.allIssues.where((i) => !test(i)).toList();
    await database.batchesDao.saveReview(
      current.row.id,
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
    );
  }

  /// Hides the check issue [issue] for good: it is removed now and kept
  /// out when the checks run again, until the paragraph is translated anew.
  Future<void> ignoreIssue(
    String bookId,
    int batchIndex,
    TranslationIssue issue,
  ) async {
    final current = await _writable(bookId, batchIndex);
    final marker = TranslationIssue.ignoring(issue);
    final issues = [
      for (final i in current.allIssues)
        if (i.origin != IssueOrigin.check || i.ignoreKey != marker.ignoreKey) i,
      marker,
    ];
    await database.batchesDao.saveReview(
      current.row.id,
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
    );
  }

  /// Translates a stored batch again and saves the result with its checks.
  Future<ReviewBatch> retranslate({
    required String bookId,
    required int batchIndex,
    required AIService aiService,
    required List<GlossaryEntry> glossary,
    required TranslationContextSettings settings,
    CancelToken? cancelToken,
  }) async {
    final current = await _writable(bookId, batchIndex);
    final titles = ReviewBatch._titles(current.row.chapterTitles);
    final pair = await languages(bookId);
    final TranslationResult result;
    if (settings.longContext && aiService.supportsToolCalls) {
      result =
          await TranslationSessionService(
            aiService: aiService,
            db: database,
          ).translateBatch(
            bookId: bookId,
            batchIndex: batchIndex,
            batchText: current.row.originalText,
            glossary: glossary,
            settings: settings,
            cancelToken: cancelToken,
            languages: pair,
          );
    } else {
      result = await TranslationEngine.translateChaptersMarkdown(
        aiService: aiService,
        chapterHtmlList: PreparedBatch.splitBatchPages(
          current.row.originalText,
        ),
        glossary: glossary,
        overallSummary: '',
        priorChapterSummaries: const [],
        chapterTitles: titles,
        cancelToken: cancelToken,
        batchIndex: batchIndex,
        contextLength: settings.contextLength,
        languages: pair,
      );
    }
    final output = result.output;
    if (output == null) {
      throw StateError(
        'The model gave no usable answer for batch $batchIndex.',
      );
    }
    await database.batchesDao.saveReviewedTranslation(
      current.row.id,
      translatedText: output.translatedHtml,
      sourceMarkdown: BatchDocument.encodePages(output.document.sourcePages),
      translatedMarkdown: BatchDocument.encodePages(
        output.document.translatedPages,
      ),
      reviewStatus: output.status,
      issues: TranslationIssue.encodeList(output.issues),
      isTranslated: !output.hasErrors,
      chapterTitles: current.row.chapterTitles,
    );
    return batch(bookId, batchIndex);
  }

  void _requireEditable(ReviewBatch batch) {
    if (batch.isLegacy) {
      throw ArgumentError(
        'Batch ${batch.batchIndex} was translated by an older version of the '
        'app and has no paragraph text to edit. Translate it again first.',
      );
    }
    if (!batch.hasText) {
      throw ArgumentError('Batch ${batch.batchIndex} is not translated yet.');
    }
  }

  /// Reads the batch, makes [change] to it and saves the result. When
  /// another save lands between the read and this save, reads the batch
  /// again and makes the change anew, so independent edits apply one
  /// after the other instead of failing.
  Future<(ReviewBatch, BatchDocument)> _change(
    String bookId,
    int batchIndex,
    List<GlossaryEntry> glossary,
    BatchDocument Function(ReviewBatch current) change,
  ) async {
    for (var attempt = 1; ; attempt++) {
      final current = await _writable(bookId, batchIndex);
      final updated = change(current);
      if (await _save(current, updated.translatedPages, glossary)) {
        return (current, updated);
      }
      if (attempt >= 5) {
        throw StaleEditException(
          'Batch $batchIndex kept changing while saving. Try again.',
        );
      }
    }
  }

  /// Throws when a paragraph in [expected] no longer reads as given.
  static void _requireUnchanged(
    ReviewBatch current,
    Map<int, String?>? expected,
  ) {
    if (expected == null) return;
    final paragraphs = current.document.paragraphs;
    for (final MapEntry(key: number, value: text) in expected.entries) {
      if (number < 1 || number > paragraphs.length) continue;
      final p = paragraphs[number - 1];
      if ((p.translation?.trim() ?? '') != (text?.trim() ?? '')) {
        throw StaleEditException(
          '${p.alias} was changed by another edit after this one was made, '
          'so it was left as it is. Make the change again on the new text.',
        );
      }
    }
  }

  /// Saves [translatedPages] over [current]. Returns false, saving
  /// nothing, when the batch was saved by someone else since [current]
  /// was read.
  Future<bool> _save(
    ReviewBatch current,
    List<String?> translatedPages,
    List<GlossaryEntry> glossary,
  ) async {
    final document = BatchDocument(
      batchIndex: current.batchIndex,
      sourcePages: current.document.sourcePages,
      translatedPages: translatedPages,
    );
    final issues = TranslationChecks.merge(
      _withoutAnsweredFlags(current, document),
      TranslationEngine.checkDocument(
        document,
        glossary: glossary,
        languages: await languages(current.row.bookId),
      ),
    );
    final originalPages = PreparedBatch.splitBatchPages(
      current.row.originalText,
    );
    final saved = await database.batchesDao.saveEditedTranslation(
      current.row.id,
      expectedRevision: current.revision,
      translatedText: TranslationEngine.renderBatch(
        originalPages,
        translatedPages,
      ),
      translatedMarkdown: BatchDocument.encodePages(translatedPages),
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
      isTranslated: !issues.any((i) => i.severity == IssueSeverity.error),
    );
    return saved;
  }

  /// The batch's issues less those [document] answers: reading flags and
  /// review notes on paragraphs whose translation it changes (whoever fixed
  /// it, the note was about the old wording), and suggestions it has taken
  /// (the paragraph now reads as suggested).
  static List<TranslationIssue> _withoutAnsweredFlags(
    ReviewBatch current,
    BatchDocument document,
  ) {
    final before = {
      for (final p in current.document.paragraphs) p.alias: p.translation,
    };
    final after = {
      for (final p in document.paragraphs) p.alias: p.translation?.trim(),
    };
    final changed = {
      for (final p in document.paragraphs)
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

  static bool _samePages(List<String?> a, List<String?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
