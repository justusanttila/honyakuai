import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../core/database/app_database.dart';
import '../../../services/app_logger.dart';

/// The book files the app keeps in its own documents folder: what a phone's
/// picker handed over (`books`), and what web novel imports download
/// (`syosetu`). A book lives in the database, so they are only on their way
/// there, and go once it is stored. The user's own files are never touched.
class OwnBookFiles {
  const OwnBookFiles({
    this.documents = getApplicationDocumentsDirectory,
    this.support = getApplicationSupportDirectory,
  });

  final Future<Directory> Function() documents;
  final Future<Directory> Function() support;

  static const _folders = ['books', 'syosetu'];

  /// How long the pages of a stopped import wait for it to go on.
  static const keepPages = Duration(days: 30);

  /// A file this new may belong to a book just being added.
  static const _settling = Duration(days: 1);

  Future<List<Directory>> _own() async {
    final docs = await documents();
    return [
      for (final name in _folders)
        Directory(p.join(docs.path, 'HonyakuAI', name)),
    ];
  }

  /// Where the file at [path] is now. An app update can move the app's
  /// documents on iOS; a file that was in them is looked for there. Null
  /// when it is gone.
  Future<String?> find(String path) async {
    if (await File(path).exists()) return path;
    try {
      for (final dir in await _own()) {
        if (!_key(path).startsWith('${p.basename(dir.path)}/')) continue;
        final moved = File(p.join(dir.path, _name(path)));
        if (await moved.exists()) return moved.path;
      }
    } on Object catch (e) {
      AppLogger().d('Could not look for $path in the documents', error: e);
    }
    return null;
  }

  /// Deletes the app's copies that no book needs: [stored], whose book was
  /// just stored, or without it everything left from earlier. The folders
  /// are shared by the libraries of every account on this device, so a file
  /// any of them still has to read stays, and nothing goes when one of them
  /// can't be asked.
  Future<void> removeUnused(AppDatabase db, {String? stored}) async {
    try {
      final own = await _own();
      final candidates = <File>[];
      if (stored != null) {
        if (!own.any((dir) => p.equals(dir.path, p.dirname(stored)))) return;
        candidates.add(File(stored));
      } else {
        final now = DateTime.now();
        for (final dir in own) {
          if (!await dir.exists()) continue;
          await for (final entry in dir.list()) {
            final age = now.difference((await entry.stat()).modified);
            if (entry is File && age > _settling) candidates.add(entry);
            if (entry is Directory && age > keepPages) {
              await entry.delete(recursive: true);
            }
          }
        }
      }
      if (candidates.isEmpty) return;
      final needed = {
        for (final book in await db.booksDao.getAllBooks())
          if (book.epubPath case final path?) _key(path),
        ...await _neededByAnyLibrary(),
      };
      for (final file in candidates) {
        if (needed.contains(_key(file.path))) continue;
        if (await file.exists()) await file.delete();
      }
    } on Object catch (e) {
      // The copies only take space; the next start tries again.
      AppLogger().w('Could not remove unused book files: $e');
    }
  }

  Future<Set<String>> _neededByAnyLibrary() async {
    final root = await support();
    final needed = <String>{};
    if (!await root.exists()) return needed;
    final folders = [
      root,
      Directory(p.join(root.path, 'databases', 'unsigned')),
    ];
    final accounts = Directory(p.join(root.path, 'databases', 'accounts'));
    if (await accounts.exists()) {
      await for (final entry in accounts.list()) {
        if (entry is Directory) folders.add(entry);
      }
    }
    for (final folder in folders) {
      final file = File(p.join(folder.path, 'app_database.sqlite'));
      if (!await file.exists()) continue;
      final library = sqlite.sqlite3.open(
        file.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        for (final row in library.select(
          'SELECT epub_path FROM books WHERE epub_path IS NOT NULL',
        )) {
          needed.add(_key(row['epub_path'] as String));
        }
      } finally {
        library.close();
      }
    }
    return needed;
  }

  static String _name(String path) => path.split(RegExp(r'[\\/]')).last;

  /// A file by its folder's name and its own: the rest of the path of the
  /// app's documents may have changed since it was noted.
  static String _key(String path) {
    final parts = path.split(RegExp(r'[\\/]'));
    return (parts.length < 2
            ? parts.last
            : '${parts[parts.length - 2]}/${parts.last}')
        .toLowerCase();
  }
}
