import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../review/domain/translation_issue.dart';
import '../domain/chapter_text.dart';

/// Reads chapters as paragraphs, and notes as the issues Review shows.
extension ChapterTexts on AppDatabase {
  /// The chapter stored in row [chapterId], with its text.
  Future<ChapterText?> chapterText(int chapterId) async {
    final chapter = await chaptersDao.getChapter(chapterId);
    if (chapter == null) return null;
    return chapterTextOf(chapter, await paragraphsDao.rowsOf(chapterId));
  }

  Future<ChapterText?> chapterTextAt(String bookId, int chapterIndex) async {
    final chapter = await chaptersDao.getChapterByBookAndIndex(
      bookId,
      chapterIndex,
    );
    if (chapter == null) return null;
    return chapterTextOf(chapter, await paragraphsDao.rowsOf(chapter.id));
  }

  /// Every chapter of the book with its text, in order.
  Future<List<ChapterText>> chapterTexts(String bookId) async {
    final rows = await paragraphsDao.rowsOfBook(bookId);
    return [
      for (final chapter in await chaptersDao.getChaptersByBook(bookId))
        chapterTextOf(chapter, rows[chapter.id] ?? const []),
    ];
  }

  /// The notes on [chapter], in the order of its text.
  Future<List<TranslationIssue>> issuesOf(ChapterText chapter) async =>
      issuesFrom(chapter, await paragraphsDao.notesOf(chapter.chapterId));

  /// Makes the notes on [paragraphs] those of [issues] that name them;
  /// an issue naming none of them goes to the first.
  Future<void> saveIssues(
    Iterable<ChapterParagraph> paragraphs,
    Iterable<TranslationIssue> issues,
  ) async {
    final list = paragraphs.toList();
    if (list.isEmpty) return;
    final wanted = {
      for (final p in list)
        for (final row in p.rows) row.id: <ParagraphNotesCompanion>[],
    };
    final byAlias = {for (final p in list) p.alias: p.id};
    for (final issue in issues) {
      wanted[byAlias[issue.alias] ?? list.first.id]!.add(noteOf(issue));
    }
    await paragraphsDao.replaceNotes(wanted);
  }
}

/// [chapter] with its text from [rows], which are in order.
ChapterText chapterTextOf(Chapter chapter, List<ParagraphRow> rows) {
  final paragraphs = <ChapterParagraph>[];
  var start = 0;
  for (var i = 1; i <= rows.length; i++) {
    if (i < rows.length && rows[i].joined) continue;
    final first = rows[start];
    paragraphs.add(
      ChapterParagraph(
        chapterIndex: chapter.chapterIndex,
        translation: first.translation.isEmpty ? null : first.translation,
        rows: [
          for (final row in rows.sublist(start, i))
            SourceRow(
              id: row.id,
              position: row.position,
              source: row.source,
              gapBefore: row.gapBefore,
            ),
        ],
      ),
    );
    start = i;
  }
  return ChapterText(
    chapterId: chapter.id,
    chapterIndex: chapter.chapterIndex,
    title: chapter.title,
    translatedTitle: chapter.translatedTitle,
    suggestedTitle: chapter.suggestedTitle,
    paragraphs: paragraphs,
  );
}

/// The notes [rows] on [chapter]'s paragraphs as issues.
List<TranslationIssue> issuesFrom(
  ChapterText chapter,
  Iterable<ParagraphNoteRow> rows,
) => [
  for (final row in rows) issueFrom(row, chapter.byRow(row.paragraphId)?.alias),
];

/// The note [row] as an issue of the paragraph [alias].
TranslationIssue issueFrom(ParagraphNoteRow row, String? alias) =>
    TranslationIssue.fromJson({
      'code': row.code,
      'severity': row.severity,
      'origin': row.origin,
      'message': row.message,
      'alias': ?alias,
      'quote': row.quote,
      'suggestion': row.suggestion,
    });

/// [issue] as a note, without the paragraph it is on.
ParagraphNotesCompanion noteOf(TranslationIssue issue) =>
    ParagraphNotesCompanion(
      code: Value(issue.code),
      severity: Value(issue.severity.name),
      origin: Value(issue.origin.name),
      message: Value(issue.message),
      quote: Value(issue.quote),
      suggestion: Value(issue.suggestion),
    );
