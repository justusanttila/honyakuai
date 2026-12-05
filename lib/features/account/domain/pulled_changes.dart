import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../books/presentation/book_cover.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import 'library_sync.dart';

/// Reloads what doesn't follow the database by itself after a sync round
/// brought other devices' changes ([scopes], from [LibrarySync.pulled]).
/// The library, book pages, glossary and review lists watch their tables,
/// so drift tells them; the chapter list and the reader are built once per
/// book structure, so they are told the structure moved on, and covers are
/// looked up again when pictures came.
void showPulledChanges(Ref ref, Set<String> scopes) {
  final books = scopes.where(
    (scope) => scope != LibrarySync.picturesArrived && scope != 'library',
  );
  if (books.isNotEmpty) {
    ref.read(bookStructureRevisionProvider.notifier).state++;
  }
  if (scopes.contains(LibrarySync.picturesArrived) || books.isNotEmpty) {
    ref.invalidate(bookCoverProvider);
  }
}
