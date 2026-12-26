import '../../paragraphs/domain/chapter_text.dart';
import 'translation_issue.dart';

/// A chapter as the review list shows it: how much of it is translated and
/// what was noted about it, without its text.
class ReviewChapter {
  ReviewChapter({
    required this.chapterId,
    required this.chapterIndex,
    required this.title,
    required this.paragraphCount,
    required this.translatedCount,
    required this.allIssues,
    this.suggestedTitle,
  }) : issues = TranslationIssue.visible(allIssues);

  final int chapterId;

  /// The chapter's place in the book, from 0.
  final int chapterIndex;

  /// The title as the chapter list shows it: translated where it is.
  final String title;

  /// A better title the model has for it, until the user settles it.
  final String? suggestedTitle;
  final int paragraphCount;
  final int translatedCount;

  /// Every stored issue, including hidden ignore markers.
  final List<TranslationIssue> allIssues;

  /// The issues to show and act on.
  final List<TranslationIssue> issues;

  /// The chapter's number as people count: from 1.
  int get number => chapterIndex + 1;

  bool get hasText => translatedCount > 0;
  bool get isTranslated => translatedCount == paragraphCount;

  /// See [ReviewStatus].
  String get status => !hasText && issues.isEmpty
      ? ReviewStatus.pending
      : ReviewStatus.fromIssues(issues);

  String get label =>
      title.trim().isEmpty ? 'Chapter $number' : 'Chapter $number · $title';
}

/// A chapter open in Review, with its text.
class OpenChapter extends ReviewChapter {
  OpenChapter(this.document, List<TranslationIssue> issues)
    : super(
        chapterId: document.chapterId,
        chapterIndex: document.chapterIndex,
        title: document.shownTitle,
        suggestedTitle: document.suggestedTitle,
        paragraphCount: document.paragraphs.length,
        translatedCount: document.paragraphs
            .where((p) => p.isTranslated)
            .length,
        allIssues: issues,
      );

  final ChapterText document;
}

/// A book's original title and its translated one (empty when not set).
class BookTitles {
  const BookTitles({
    required this.original,
    required this.translated,
    this.synopsis = '',
    this.tags = const [],
  });

  final String original;
  final String translated;
  final String synopsis;
  final List<String> tags;
}

/// Thrown when text was changed by something else since it was read, so
/// that a change made for the old text is not saved over the new one.
class StaleEditException implements Exception {
  StaleEditException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Thrown when a chapter would be changed while a translation run is still
/// to translate it.
class ChapterBusyException implements Exception {
  ChapterBusyException(this.chapterIndex);
  final int chapterIndex;
  @override
  String toString() =>
      'Chapter ${chapterIndex + 1} is being translated right now. It can be '
      'edited once the run has translated it.';
}
