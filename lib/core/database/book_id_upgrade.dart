import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/app_logger.dart';
import '../utils/book_id.dart';
import 'app_database.dart';

/// Gives every book still stored under a hash of its path an id that names
/// the book (see `book_id.dart`): its web novel's site and code, or a hash
/// of its file's bytes. A book whose file is gone, or whose file is already
/// another book's, gets a random id instead.
///
/// Its chapters and assistant chats move with it, and so do the
/// places kept beside the database under the old id: the reader's place,
/// the translation queue and the book open last. Runs on every start and
/// does nothing once no old ids are left. Returns the ids it changed.
Future<Map<String, String>> upgradeBookIds(
  AppDatabase db,
  SharedPreferences prefs,
) async {
  final renamed = <String, String>{};
  try {
    final books = await db.booksDao.getAllBooks();
    final taken = {for (final b in books) b.id};
    for (final book in books) {
      if (!isLegacyBookId(book.id)) continue;
      var id = await _idFor(book);
      if (taken.contains(id)) id = randomBookId();
      await renameBook(db, book.id, id);
      taken
        ..remove(book.id)
        ..add(id);
      renamed[book.id] = id;
    }
    if (renamed.isNotEmpty) {
      await _movePrefs(prefs, renamed);
      AppLogger().i('Gave ${renamed.length} books ids that name the book');
    }
  } catch (e, st) {
    // Books left under old ids still work; the next start tries again.
    AppLogger().e('Could not give books new ids', error: e, stackTrace: st);
  }
  return renamed;
}

Future<String> _idFor(Book book) async {
  final path = book.epubPath;
  if (path == null) return randomBookId();
  final web = webNovelBookIdOfPath(path);
  if (web != null) return web;
  try {
    final file = File(path);
    if (await file.exists()) return await fileBookId(file);
  } catch (_) {
    // An unreadable file is the same as a missing one.
  }
  return randomBookId();
}

/// Moves the book stored as [from], with everything stored under its id,
/// to [to] in one transaction.
Future<void> renameBook(AppDatabase db, String from, String to) =>
    db.transaction(() async {
      final book = await db.booksDao.getBook(from);
      if (book == null) return;
      await db.into(db.books).insert(book.copyWith(id: to));
      for (final table in [
        'chapters',
        'translation_edits',
        'ai_sessions',
        'book_images',
      ]) {
        await db.customUpdate(
          'UPDATE $table SET book_id = ? WHERE book_id = ?',
          variables: [Variable.withString(to), Variable.withString(from)],
          updates: {
            db.chapters,
            db.translationEdits,
            db.aiSessions,
            db.bookImages,
          },
        );
      }
      await (db.delete(db.books)..where((b) => b.id.equals(from))).go();
    });

Future<void> _movePrefs(
  SharedPreferences prefs,
  Map<String, String> renamed,
) async {
  for (final MapEntry(key: from, value: to) in renamed.entries) {
    final place = prefs.getString('reader_position_$from');
    if (place != null) {
      await prefs.setString('reader_position_$to', place);
      await prefs.remove('reader_position_$from');
    }
    final readAt = prefs.getInt('reader_read_at_$from');
    if (readAt != null) {
      await prefs.setInt('reader_read_at_$to', readAt);
      await prefs.remove('reader_read_at_$from');
    }
  }

  const queueKey = 'translation_queue';
  final queue = prefs.getString(queueKey);
  if (queue != null && queue.isNotEmpty) {
    try {
      final items = jsonDecode(queue);
      if (items is List) {
        for (final item in items) {
          if (item is Map && renamed.containsKey(item['bookId'])) {
            item['bookId'] = renamed[item['bookId']];
          }
        }
        await prefs.setString(queueKey, jsonEncode(items));
      }
    } catch (_) {
      // A queue that can't be read is dropped by the queue itself.
    }
  }

  const openKey = 'epub_path';
  final open = prefs.getString(openKey);
  if (open != null && isMissingFilePath(open)) {
    final from = open.substring('missing-file:'.length);
    final to = renamed[from];
    if (to != null) await prefs.setString(openKey, missingFilePath(to));
  }
}
