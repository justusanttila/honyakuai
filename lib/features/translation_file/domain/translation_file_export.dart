import 'dart:convert';

import '../../../core/database/app_database.dart';
import '../../books/data/book_image_store.dart';
import 'translation_file.dart';

/// Makes the translation file of a stored book: every chapter, translated
/// or not, so the file is a whole book on its own.
Future<TranslationFile> translationFileOf(
  AppDatabase db,
  BookImageStore images,
  String bookId, {
  required String targetLanguage,
}) async {
  final book = await db.booksDao.getBook(bookId);
  if (book == null) throw const TranslationFileException('The book is gone.');
  final projectId = book.projectId;
  final series = projectId == null
      ? null
      : await db.projectsDao.getProject(projectId);
  final rows = await db.paragraphsDao.rowsOfBook(bookId);
  final notes = <int, List<Map<String, dynamic>>>{};
  for (final (chapterIndex: _, position: _, :note)
      in await db.paragraphsDao.placedNotesOf(bookId)) {
    (notes[note.paragraphId] ??= []).add({
      'code': note.code,
      'severity': note.severity,
      'origin': note.origin,
      'message': note.message,
      'quote': ?note.quote,
      'suggestion': ?note.suggestion,
    });
  }
  final summaries = {
    for (final line in await db.summariesDao.linesOf(bookId)) line.rowId: line,
  };
  return TranslationFile(
    bookId: bookId,
    targetLanguage: targetLanguage,
    book: {
      'title': book.title,
      'author': ?book.author,
      'language': book.language,
      'translated_title': ?book.translatedTitle,
      'translated_author': ?book.translatedAuthor,
      'input_style': ?book.inputStyle,
      'synopsis': ?book.synopsis,
      'tags': ?_list(book.tags),
      'translated_synopsis': ?book.translatedSynopsis,
      'translated_tags': ?_list(book.translatedTags),
      'total_chapters': ?book.totalChapters,
      'story_status': ?book.storyStatus,
      'cover_url': ?book.coverUrl,
      'cover_picture': ?book.coverPicture,
      'source_url': ?book.sourceUrl,
      'story_started_at': ?book.storyStartedAt?.millisecondsSinceEpoch,
      'latest_chapter_at': ?book.latestChapterAt?.millisecondsSinceEpoch,
    },
    seriesName: series?.name,
    honorifics: series?.honorifics,
    glossary: [
      for (final entry in await db.glossaryDao.getProjectUserEntries(projectId))
        FileTerm(
          term: entry.term,
          translation: entry.preferredEn,
          notes: entry.notes,
          reading: entry.reading,
          gender: entry.gender,
          priority: entry.priority,
          aliases: entry.aliases,
        ),
    ],
    chapters: [
      for (final chapter in await db.chaptersDao.getChaptersByBook(bookId))
        FileChapter(
          index: chapter.chapterIndex,
          title: chapter.title,
          translatedTitle: chapter.translatedTitle,
          titleByHand: chapter.titleByHand,
          suggestedTitle: chapter.suggestedTitle,
          htmlPrefix: chapter.htmlPrefix,
          htmlSuffix: chapter.htmlSuffix,
          sourceHref: chapter.sourceHref,
          originalFilename: chapter.originalFilename,
          imageRefs: chapter.imageRefs,
          sourceUrl: chapter.sourceUrl,
          siteNumber: chapter.siteNumber,
          lineCount: chapter.paragraphCount,
          lines: [
            for (final row in rows[chapter.id] ?? const <ParagraphRow>[])
              FileLine(
                at: row.position,
                source: row.source,
                translation: row.translation,
                gap: row.gapBefore,
                joined: row.joined,
                notes: notes[row.id] ?? const [],
                summary: summaries[row.id]?.text,
                summaryOutdated: summaries[row.id]?.outdated ?? false,
              ),
          ],
        ),
    ],
    pictures: await images.filePicturesOf(bookId),
  );
}

List<dynamic>? _list(String? json) {
  if (json == null) return null;
  final decoded = jsonDecode(json);
  return decoded is List ? decoded : null;
}
