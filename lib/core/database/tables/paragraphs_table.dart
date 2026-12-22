import 'package:drift/drift.dart';

import 'books_table.dart';
import 'chapters_table.dart';

/// The book's text, a row for each line of the original with its
/// translation beside it. A row always is one line of the original: when
/// two lines are one sentence, the second is [joined] to the first, and a
/// line whose translation needs two paragraphs has a line break in it.
@DataClassName('ParagraphRow')
@TableIndex(name: 'paragraphs_untranslated', columns: {#chapterId, #position})
class Paragraphs extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get chapterId =>
      integer().references(Chapters, #id, onDelete: KeyAction.cascade)();

  /// The line's place in the chapter, from 0. No two lines share one, but
  /// the table doesn't insist: when an author adds a line, the places after
  /// it move one by one, here and as they come from another device.
  IntColumn get position => integer()();

  /// Whether the author left a break between scenes before the line.
  BoolColumn get gapBefore => boolean().withDefault(const Constant(false))();

  /// Whether the line goes on with the paragraph above. That paragraph's
  /// first row holds the translation of them all; this one's is empty.
  BoolColumn get joined => boolean().withDefault(const Constant(false))();

  /// The original as Markdown, with readings as `{野中|のなか}`, headings
  /// as `# …` and pictures as `{{IMG:n}}` (a place in the chapter's
  /// `image_refs`).
  TextColumn get source => text()();

  /// The translation as Markdown; empty until the line is translated.
  TextColumn get translation => text().withDefault(const Constant(''))();

  /// The row's id on every device, for sync (`drift_row_sync`):
  /// `<book>/<chapter>/<position>` from where the line was first. Filled
  /// when sync is installed.
  TextColumn get uid => text().nullable()();
}

/// What was noted about a paragraph: problems the checks found, the AI
/// review's notes, passages flagged while reading, and checks the user
/// chose to ignore. The fields are those of `TranslationIssue`.
@DataClassName('ParagraphNoteRow')
@TableIndex(name: 'paragraph_notes_paragraph', columns: {#paragraphId})
class ParagraphNotes extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get paragraphId =>
      integer().references(Paragraphs, #id, onDelete: KeyAction.cascade)();

  TextColumn get code => text()();
  TextColumn get severity => text()();
  TextColumn get origin => text()();
  TextColumn get message => text()();

  /// The words it is about, and what to put instead.
  TextColumn get quote => text().nullable()();
  TextColumn get suggestion => text().nullable()();

  /// The row's id on every device, for sync. Filled when sync is installed.
  TextColumn get uid => text().nullable()();
}

/// A place in a book the user marked while reading. It holds on to its
/// line rather than to words or a page, so it stays through a new
/// translation and through any text size.
@DataClassName('BookmarkRow')
@TableIndex(name: 'bookmarks_paragraph', columns: {#paragraphId})
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get paragraphId =>
      integer().references(Paragraphs, #id, onDelete: KeyAction.cascade)();

  DateTimeColumn get createdAt => dateTime()();

  /// The row's id on every device, for sync. Filled when sync is installed.
  TextColumn get uid => text().nullable()();
}

/// What happens in the story at a paragraph, in a sentence or two: the
/// chapter's summary is its lines in order. The model writes them with the
/// translation, and the assistant finds earlier events by them. A paragraph
/// has one at most.
@DataClassName('SummaryLineRow')
@TableIndex(name: 'summary_lines_paragraph', columns: {#paragraphId})
class SummaryLines extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get paragraphId =>
      integer().references(Paragraphs, #id, onDelete: KeyAction.cascade)();

  /// The line, in the translation's language.
  TextColumn get body => text()();

  /// Whether the translation near it was changed by hand since, so it may
  /// not be right any more.
  BoolColumn get outdated => boolean().withDefault(const Constant(false))();

  /// The row's id on every device, for sync. Filled when sync is installed.
  TextColumn get uid => text().nullable()();
}

/// The latest changes to a book's translation with the text from before
/// them, so an edit can be undone also after the app was closed. Stays on
/// the device.
@DataClassName('TranslationEditRow')
class TranslationEdits extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();

  /// What was done, as the undo button says it.
  TextColumn get description => text()();

  /// The assistant's answer that made the change, so all of it can be
  /// undone together.
  TextColumn get turnId => text().nullable()();

  /// The rows changed: JSON, see `TranslationEdit`.
  TextColumn get changes => text()();

  DateTimeColumn get at => dateTime()();
}
