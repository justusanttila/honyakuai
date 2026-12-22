import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../books/presentation/book_cover.dart';
import '../../input/domain/web_novel_source_refill.dart';
import '../../projects/presentation/project_controller.dart';
import '../../reader/data/reading_places.dart';
import '../../reader/presentation/reader_providers.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import 'library_sync.dart';

/// Reloads what doesn't follow the database by itself after a sync round
/// brought other devices' changes ([scopes], from [LibrarySync.pulled]).
/// The library, book pages, glossary and review lists watch their tables,
/// so drift tells them; the chapter list and the reader are built once per
/// book structure, so they are told the structure moved on, and covers are
/// looked up again when pictures came. A reading place from another device
/// that is newer than this one's is taken. Web novels that came without the
/// lines still to translate, which stayed on the other device, download them
/// from the site ([WebNovelSourceRefill]).
void showPulledChanges(Ref ref, Set<String> scopes) {
  final books = scopes.where(
    (scope) =>
        scope != LibrarySync.picturesArrived &&
        scope != 'library' &&
        !scope.startsWith(LibrarySync.placeArrived),
  );
  final places = [
    for (final scope in scopes)
      if (scope.startsWith(LibrarySync.placeArrived))
        scope.substring(LibrarySync.placeArrived.length),
  ];
  if (places.isNotEmpty) _takePlaces(ref, places);
  if (scopes.contains('library')) {
    unawaited(ref.read(projectControllerProvider).followOpenBook());
  }
  if (books.isNotEmpty) {
    ref.read(bookStructureRevisionProvider.notifier).state++;
    refillWebNovelSources(ref, books.where(_isWebNovelId).toList());
  }
  if (scopes.contains(LibrarySync.picturesArrived) || books.isNotEmpty) {
    ref.invalidate(bookCoverProvider);
  }
}

Future<void> _takePlaces(Ref ref, List<String> bookIds) async {
  final places = ReadingPlaces(
    ref.read(databaseProvider),
    ref.read(sharedPreferencesProvider),
  );
  var any = false;
  for (final bookId in bookIds) {
    if (await places.take(bookId)) {
      any = true;
      ref.invalidate(readerPositionProvider(bookId));
    }
  }
  if (any) ref.invalidate(lastReadProvider);
}

bool _isWebNovelId(String bookId) =>
    bookId.startsWith('syosetu-') || bookId.startsWith('kakuyomu-');

/// Downloads the Japanese of web novels [bookIds] that lack it, one after
/// another. A failure (offline, a removed novel) is logged; opening the
/// book or translating it tries again.
Future<void> refillWebNovelSources(Ref ref, List<String> bookIds) async {
  if (bookIds.isEmpty) return;
  final refill = WebNovelSourceRefill(
    db: ref.read(databaseProvider),
    importer: ref.read(syosetuImporterFactoryProvider),
  );
  for (final bookId in bookIds) {
    try {
      if (!await refill.needsSource(bookId)) continue;
      final result = await refill.run(bookId);
      if (result.filled > 0) {
        ref.read(bookStructureRevisionProvider.notifier).state++;
      }
    } on Object catch (error) {
      AppLogger().w('Could not download the Japanese of $bookId: $error');
    }
  }
}
