import 'package:drift/drift.dart';

import 'books_table.dart';

/// The pictures a book carries (an EPUB's images), kept by the app at
/// import so the book no longer needs its file. The bytes are a file named
/// by [sha256] in the app's `book_images` folder (`BookImageStore`); this
/// row says which book holds it and under what path.
@DataClassName('BookImage')
class BookImages extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();

  /// The picture's path in the book, relative to the EPUB's package
  /// document (`Images/cover.jpg`), as the chapters refer to it.
  TextColumn get path => text()();

  /// SHA-256 of the bytes, in hex: names the file holding them.
  TextColumn get sha256 => text()();

  TextColumn get mediaType => text()();

  IntColumn get byteSize => integer()();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {bookId, path},
  ];
}
