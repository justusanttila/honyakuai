import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../domain/book_details_service.dart';

final bookDetailsServiceProvider = Provider<BookDetailsService>(
  (ref) => BookDetailsService(ref.watch(databaseProvider)),
);

/// One stored book, kept up to date.
final bookProvider = StreamProvider.autoDispose.family<Book?, String>(
  (ref, bookId) => ref.watch(databaseProvider).booksDao.watchBook(bookId),
);
