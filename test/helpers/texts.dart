import 'package:drift/drift.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/database/daos/paragraphs_dao.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

/// A line of a chapter: the original and its translation, if any.
typedef Line = (String source, String? translation);

/// A chapter as the app reads it, without a database. Lines listed in
/// [joined] and [gaps] (by number, from 1) go on with the one above or come
/// after a break between scenes.
ChapterText textOf(
  List<Line> lines, {
  int chapterIndex = 0,
  int firstId = 1,
  String title = '第一話',
  String translatedTitle = '',
  Set<int> joined = const {},
  Set<int> gaps = const {},
}) => chapterTextOf(
  Chapter(
    id: chapterIndex + 1,
    bookId: 'book',
    chapterIndex: chapterIndex,
    title: title,
    translatedTitle: translatedTitle,
    titleByHand: false,
    htmlPrefix: '',
    htmlSuffix: '',
    sourceHref: '',
    imageRefs: '[]',
    paragraphCount: lines.length,
  ),
  [
    for (final (i, (source, translation)) in lines.indexed)
      ParagraphRow(
        id: firstId + i,
        chapterId: chapterIndex + 1,
        position: i,
        gapBefore: gaps.contains(i + 1),
        joined: joined.contains(i + 1),
        source: source,
        translation: translation ?? '',
      ),
  ],
);

extension SeedTexts on AppDatabase {
  Future<void> seedBook(
    String id, {
    String title = 'Book',
    String language = 'ja',
    int? projectId,
  }) => booksDao.upsertBook(
    BooksCompanion.insert(
      id: id,
      title: title,
      language: language,
      createdAt: DateTime(2026),
      lastAccessedAt: DateTime(2026),
      projectId: Value(projectId),
    ),
  );

  /// Stores a chapter of [bookId] with its text, and returns its row's id.
  Future<int> seedChapter(
    String bookId,
    int index,
    List<Line> lines, {
    String? title,
    String translatedTitle = '',
    String imageRefs = '[]',
    String? sourceUrl,
    Set<int> joined = const {},
    Set<int> gaps = const {},
    List<TranslationIssue> issues = const [],
  }) async {
    final id = await into(chapters).insert(
      ChaptersCompanion.insert(
        bookId: bookId,
        chapterIndex: index,
        title: title ?? '第${index + 1}話',
        translatedTitle: translatedTitle,
        htmlPrefix: '',
        htmlSuffix: '',
        sourceHref: '',
        imageRefs: imageRefs,
        sourceUrl: Value(sourceUrl),
        paragraphCount: Value(lines.length),
      ),
    );
    await batch((b) {
      b.insertAll(paragraphs, [
        for (final (i, (source, translation)) in lines.indexed)
          ParagraphsCompanion.insert(
            chapterId: id,
            position: i,
            source: source,
            translation: Value(translation ?? ''),
            joined: Value(joined.contains(i + 1)),
            gapBefore: Value(gaps.contains(i + 1)),
          ),
      ]);
    });
    if (issues.isNotEmpty) {
      await saveIssues((await chapterText(id))!.paragraphs, issues);
    }
    return id;
  }

  /// The translations of the chapter at [index], line by line.
  Future<List<String>> translationsOf(String bookId, int index) async {
    final chapter = await chaptersDao.getChapterByBookAndIndex(bookId, index);
    return [
      for (final row in await paragraphsDao.rowsOf(chapter!.id))
        row.translation,
    ];
  }
}

/// A chapter whose [source] and [translated] pair up line by line. An empty
/// line, or a missing one, is not translated.
ChapterText paired(String source, String translated, {int chapterIndex = 0}) {
  final left = [
    for (final line in source.split('\n'))
      if (line.trim().isNotEmpty) line,
  ];
  final right = [
    for (final line in translated.split('\n'))
      if (line.trim().isNotEmpty) line,
  ];
  return textOf([
    for (final (i, line) in left.indexed) (line, right.elementAtOrNull(i)),
  ], chapterIndex: chapterIndex);
}

/// A row of the chapter list, without a database: a chapter of ten
/// paragraphs, [translated] of them translated.
ChapterCounts listedChapter(
  int chapterIndex, {
  String? title,
  String translatedTitle = '',
  String? suggestedTitle,
  int translated = 0,
}) => ChapterCounts(
  chapterId: chapterIndex + 1,
  bookId: 'book',
  chapterIndex: chapterIndex,
  title: title ?? '第${chapterIndex + 1}話',
  translatedTitle: translatedTitle,
  suggestedTitle: suggestedTitle,
  lines: 10,
  paragraphs: 10,
  translated: translated,
  sourceLength: 100,
  untranslatedLength: 100 - translated * 10,
  paragraphCount: 10,
);
