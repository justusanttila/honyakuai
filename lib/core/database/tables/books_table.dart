import 'package:drift/drift.dart';

/// Books table stores book-level metadata
@DataClassName('Book')
class Books extends Table {
  /// Unique book identifier
  TextColumn get id => text()();

  /// Book title
  TextColumn get title => text()();

  /// Book author (nullable)
  TextColumn get author => text().nullable()();

  /// Source language
  TextColumn get language => text()();

  /// Path to original EPUB file (nullable)
  TextColumn get epubPath => text().nullable()();

  /// Path to glossary YAML (nullable)
  TextColumn get yamlPath => text().nullable()();

  /// Translated book title (nullable)
  TextColumn get translatedTitle => text().nullable()();

  /// Translated book author (nullable)
  TextColumn get translatedAuthor => text().nullable()();

  /// Creation timestamp
  DateTimeColumn get createdAt => dateTime()();

  /// Last access timestamp
  DateTimeColumn get lastAccessedAt => dateTime()();

  /// The project (series) the book belongs to. Null only until the app
  /// next starts, when such a book joins the first project.
  IntColumn get projectId => integer().nullable()();

  /// The input format the file was added with (e.g. `epub`).
  TextColumn get inputStyle => text().nullable()();

  /// The story's synopsis as its site or file gives it.
  TextColumn get synopsis => text().nullable()();

  /// The story's tags, a JSON list of strings.
  TextColumn get tags => text().nullable()();

  /// The synopsis in English, once translated.
  TextColumn get translatedSynopsis => text().nullable()();

  /// The tags in English (a JSON list, in the order of [tags]).
  TextColumn get translatedTags => text().nullable()();

  /// Chapters the web novel has on its site, as last seen.
  IntColumn get totalChapters => integer().nullable()();

  /// `finished`, `ongoing`, `on hiatus` or `short story`, when known.
  TextColumn get storyStatus => text().nullable()();

  /// A cover picture's address, when the site has one.
  TextColumn get coverUrl => text().nullable()();

  /// When the details above were last looked up on the site.
  DateTimeColumn get detailsUpdatedAt => dateTime().nullable()();

  /// When the book's pictures were copied out of its file into
  /// `book_images`. Null until then (or for a book with nothing to copy,
  /// such as a web novel, whose pictures are on the web).
  DateTimeColumn get imagesStoredAt => dateTime().nullable()();

  /// The web novel's page on its site (its table of contents), so the
  /// original can be opened. Null for a book from a file.
  TextColumn get sourceUrl => text().nullable()();

  /// The book's cover: the path of one of its pictures in `book_images`
  /// (an EPUB's own cover, a web novel illustration, or a picture file the
  /// user chose, stored under [BookImageStore.pickedCoverPrefix]). Empty
  /// when the book shows no cover; null until an EPUB's cover was looked
  /// for (a web novel then shows its site's [coverUrl], if any).
  TextColumn get coverPicture => text().nullable()();

  /// When a web novel's first chapter came out on its site.
  DateTimeColumn get storyStartedAt => dateTime().nullable()();

  /// When a web novel's newest chapter came out on its site.
  DateTimeColumn get latestChapterAt => dateTime().nullable()();

  /// The hash of the [coverPicture]'s bytes, kept by a trigger (see
  /// `LibrarySync`), so a device that hasn't downloaded the book still
  /// shows its cover: the library syncs to every device, the book's
  /// pictures only with the book.
  TextColumn get coverSha256 => text().nullable()();

  /// Where the reader was, on whichever device read last: a
  /// `ReaderPosition` as JSON with `at`, its time in milliseconds.
  TextColumn get readingPlace => text().nullable()();

  /// Whether this device holds the book's chapters and text: null when
  /// it does; `cloud` when they are only in the cloud (the book came from
  /// another device, or its download was removed here); `downloading`
  /// while they come. Never synced.
  TextColumn get downloadState => text().nullable()();

  /// The book is read in its own language, without translating it: the
  /// reader shows the original text and the library and book page don't
  /// ask for a translation. Translating later clears it.
  BoolColumn get readAsIs => boolean().withDefault(const Constant(false))();

  /// When the reader began following the web novel: its site is asked for
  /// new chapters now and then. Null for a book that isn't followed.
  DateTimeColumn get followedAt => dateTime().nullable()();

  /// How many chapters the site had when the reader last looked at the
  /// followed book, on any device; those since are its new ones.
  IntColumn get seenChapters => integer().nullable()();

  /// How far the book was ever read, on any device: the chapters from the
  /// start up to the furthest one read to its end. Reading an old chapter
  /// again leaves it where it is. Null for a book not read yet.
  IntColumn get chaptersRead => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
