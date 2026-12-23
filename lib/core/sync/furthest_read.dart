import 'package:drift/drift.dart';
import 'package:drift_row_sync/drift_row_sync.dart';

import '../database/app_database.dart';

/// Keeps the furthest of what two devices read of a book.
///
/// Both may read on before they sync, and by clock alone the later one
/// would win, also when it is chapters behind. The device whose number lost
/// though it was higher writes it again, and it goes out to the others.
Future<void> keepFurthestRead(
  GeneratedDatabase db,
  RowConflict conflict,
) async {
  if (conflict.column != 'chapters_read') return;
  final (lost, bookId) = (conflict.lost, conflict.key);
  if (db is! AppDatabase || lost is! int || bookId is! String) return;
  await db.booksDao.raiseChaptersRead(bookId, lost);
}
