import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_queue_card.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

QueueItem _item(
  String id,
  String bookId, {
  QueueItemStatus status = QueueItemStatus.waiting,
  String? message,
}) => QueueItem(
  id: id,
  bookId: bookId,
  title: bookId,
  status: status,
  message: message,
);

void main() {
  group('bookQueueStatus', () {
    test('counts the books before it, the running one included', () {
      final queue = TranslationQueueState(
        items: [
          _item('1', 'a', status: QueueItemStatus.running),
          _item('2', 'b'),
          _item('3', 'c'),
        ],
      );
      final status = bookQueueStatus(queue, bookId: 'c', runningBookId: 'a');
      expect(status?.headline, 'In the queue: 2 books before it');
      expect(status?.item.id, '3');
    });

    test('says when the paused queue has it next', () {
      final queue = TranslationQueueState(
        items: [_item('1', 'a')],
        paused: true,
      );
      expect(
        bookQueueStatus(queue, bookId: 'a')?.headline,
        'Queue paused: this book is next',
      );
    });

    test('shows nothing for a book running now, done, or not queued', () {
      final queue = TranslationQueueState(
        items: [
          _item('1', 'a', status: QueueItemStatus.running),
          _item('2', 'b', status: QueueItemStatus.done),
        ],
      );
      expect(bookQueueStatus(queue, bookId: 'a', runningBookId: 'a'), isNull);
      expect(bookQueueStatus(queue, bookId: 'b', runningBookId: 'a'), isNull);
      expect(bookQueueStatus(queue, bookId: 'z', runningBookId: 'a'), isNull);
    });

    test('a failed item shows until the book waits again', () {
      final failed = TranslationQueueState(
        items: [
          _item('1', 'a', status: QueueItemStatus.failed, message: 'No key'),
        ],
      );
      expect(
        bookQueueStatus(failed, bookId: 'a')?.headline,
        'Queued translation failed',
      );
      final again = TranslationQueueState(
        items: [...failed.items, _item('2', 'a')],
      );
      expect(bookQueueStatus(again, bookId: 'a')?.item.id, '2');
    });
  });

  testWidgets('a queued book\'s page says where it is in the queue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The queue opens paused when it has waiting items, so nothing runs.
    SharedPreferences.setMockInitialValues({
      'translation_queue': QueueItem.encodeList([
        _item('1', 'other'),
        _item('2', 'book'),
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final project = await db.projectsDao.ensureProject();
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'book',
            title: '本',
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            projectId: Value(project),
            inputStyle: const Value('epub'),
            totalChapters: const Value(12),
          ),
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: BookScreen(bookId: 'book')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('book-queue')), findsOneWidget);
    expect(find.text('Queue paused: 1 book before it'), findsOneWidget);
    expect(find.text('All untranslated chapters'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Show queue'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  });
}
