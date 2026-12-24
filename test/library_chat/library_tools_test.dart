import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/input/domain/syosetu/narou_search_api.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_search_agent.dart';
import 'package:honyakuai/features/library_chat/domain/library_book.dart';
import 'package:honyakuai/features/library_chat/domain/library_proposal.dart';
import 'package:honyakuai/features/library_chat/domain/library_tools.dart';
import 'package:honyakuai/features/library_chat/presentation/library_proposal_card.dart';
import 'package:honyakuai/features/library_chat/presentation/library_proposals.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late BookNames names;
  late LibraryTools tools;
  late ProviderContainer container;
  late NovelSearch chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    for (final (i, (title, english)) in [
      ('農業', 'Farming'),
      ('悪役令嬢', null),
      ('怪談', 'Ghosts'),
    ].indexed) {
      final project = await db.projectsDao.createProject('Series $i');
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: 'book$i',
              title: title,
              translatedTitle: Value(english),
              language: 'ja',
              projectId: Value(project),
              tags: const Value('["タグ"]'),
              synopsis: Value('あ' * 500),
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
            ),
          );
    }
    for (var chapter = 0; chapter < 3; chapter++) {
      final id = await db
          .into(db.chapters)
          .insert(
            ChaptersCompanion.insert(
              bookId: 'book0',
              chapterIndex: chapter,
              title: '第${chapter + 1}話',
              translatedTitle: '',
              htmlPrefix: '',
              htmlSuffix: '',
              imageRefs: '[]',
              sourceHref: 'c$chapter',
            ),
          );
      await db
          .into(db.paragraphs)
          .insert(
            ParagraphsCompanion.insert(
              chapterId: id,
              position: 0,
              source: '朝。',
              translation: Value(chapter == 0 ? 'Morning.' : ''),
            ),
          );
    }
    names = BookNames();
    final books = [
      for (final b in await db.booksDao.getAllBooks())
        LibraryBook(id: b.id, title: b.title, englishTitle: b.shownTitle),
    ]..sort((a, b) => a.id.compareTo(b.id));
    for (final b in books) {
      names.of(b.id);
    }
    tools = LibraryTools(
      db,
      books: () => books,
      details: BookDetailsService(db),
      lastRead: () => {'book0': DateTime(2026, 5, 4)},
      estimateTokens: (_, chapters) async => chapters.length * 100,
    );
    final prefs = await SharedPreferences.getInstance();
    chat = NovelSearch(search: NarouSearchApi().search);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        novelSearchProvider.overrideWith((ref) => chat),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<LibraryToolAnswer> run(String tool, [Map<String, dynamic>? args]) =>
      tools.run(tool, args ?? const {}, names: names, found: (_) => null);

  Future<int> projectOf(String book) async =>
      (await db.booksDao.getBook(book))!.projectId!;

  Future<Set<String>> shelvesOf(String book) async {
    final on = await db.shelvesDao.shelvesOf(await projectOf(book));
    return {
      for (final s in await db.shelvesDao.getShelves())
        if (on.contains(s.id)) s.name,
    };
  }

  test('lists the books with how far each is', () async {
    final text = (await run(LibraryTools.listTool)).text;
    expect(text, contains('There are no shelves yet.'));
    expect(
      text,
      contains(
        'b1 「農業」 (Farming); 1 translated of 3 chapters; '
        'last read 2026-05-04',
      ),
    );
    final some = await run(LibraryTools.booksTool, {
      'books': ['b1', 'b2'],
    });
    expect(some.text, contains('Tags: タグ'));
    expect(some.text, contains('あ' * 500));
  });

  test('sorts onto shelves as ticked, and undoes all of it', () async {
    final old = await db.shelvesDao.createShelf('Old');
    await db.shelvesDao.addToShelf(old, await projectOf('book0'));
    await db.shelvesDao.addToShelf(old, await projectOf('book2'));

    final answer = await run(LibraryTools.shelvesTool, {
      'shelves': [
        {
          'name': 'Calm',
          'add': ['b1', 'b2'],
        },
        {
          'name': 'old',
          'add': ['b3'],
          'remove': ['b1'],
        },
      ],
      'rename': [
        {'from': 'Old', 'to': 'Scary'},
      ],
    });
    final proposal = answer.proposal! as ShelfProposal;
    expect(proposal.newShelves, ['Calm']);
    // Already there: not listed as a change, only counted.
    expect(proposal.moves.map((m) => '${m.title} ${m.shelf} ${m.remove}'), [
      'Farming Calm false',
      '悪役令嬢 Calm false',
      'Farming Old true',
    ]);
    expect(proposal.kept['Old'], 1);
    expect(proposal.movedFrom(proposal.moves.first), 'Old');
    // Nothing has changed yet.
    expect(await shelvesOf('book0'), {'Old'});

    proposal.moves[1].chosen = false;
    // It comes back from a saved chat as it was.
    final saved = LibraryProposal.fromJson(proposal.toJson())! as ShelfProposal;
    final proposals = container.read(libraryProposalsProvider);
    await proposals.apply(saved);
    expect(saved.error, isNull);
    expect(saved.state, ProposalState.applied);
    expect(await shelvesOf('book0'), {'Calm'});
    expect(await shelvesOf('book1'), isEmpty);
    expect(await shelvesOf('book2'), {'Scary'});

    final again = LibraryProposal.fromJson(saved.toJson())!;
    await proposals.undo(again);
    expect(again.state, ProposalState.undone);
    expect(await shelvesOf('book0'), {'Old'});
    expect((await db.shelvesDao.getShelves()).map((s) => s.name), ['Old']);
  });

  test('refuses what makes no sense, in words for the model', () async {
    final unknown = await run(LibraryTools.shelvesTool, {
      'shelves': [
        {
          'name': 'X',
          'add': ['b9'],
        },
      ],
    });
    expect(unknown.isError, isTrue);
    expect(unknown.text, contains('No book is called b9'));
    final shelf = await db.shelvesDao.createShelf('Best');
    await db.shelvesDao.addToShelf(shelf, await projectOf('book0'));
    final nothing = await run(LibraryTools.shelvesTool, {
      'shelves': [
        {
          'name': 'Best',
          'add': ['b1'],
        },
      ],
    });
    expect(nothing.text, contains('changes nothing'));
    expect((await run(LibraryTools.importTool)).isError, isTrue);
  });

  test('new titles are applied, and undone to the one before', () async {
    final proposal =
        (await run(LibraryTools.titlesTool, {
              'titles': [
                {'book': 'b1', 'title': 'The Farm'},
                {'book': 'b2', 'title': 'The Villainess'},
                {'book': 'b3', 'title': 'Ghosts'},
              ],
            })).proposal!
            as TitleProposal;
    expect(proposal.titles, hasLength(2));
    final proposals = container.read(libraryProposalsProvider);
    await proposals.apply(proposal);
    expect(
      (await db.booksDao.getBook('book1'))!.translatedTitle,
      'The Villainess',
    );
    await proposals.undo(proposal);
    expect((await db.booksDao.getBook('book0'))!.translatedTitle, 'Farming');
    expect((await db.booksDao.getBook('book1'))!.shownTitle, '悪役令嬢');
  });

  test('queues only untranslated chapters, once approved', () async {
    final proposal =
        (await run(LibraryTools.queueTool, {'book': 'b1'})).proposal!
            as QueueProposal;
    expect(proposal.chapters, [1, 2]);
    expect(proposal.label, '2 chapters (2 to 3)');
    expect(proposal.tokens, 200);
    container.read(translationQueueProvider.notifier).pause();
    expect(container.read(translationQueueProvider).items, isEmpty);
    await container.read(libraryProposalsProvider).apply(proposal);
    expect(
      container.read(translationQueueProvider).items.single.chapterIndices,
      [1, 2],
    );
    final done = await run(LibraryTools.queueTool, {
      'book': 'b1',
      'to_chapter': 1,
    });
    expect(done.isError, isTrue);
  });

  test('the queue it starts reads the books as usual', () async {
    // Not read from its file, so the queue says so instead of translating.
    final proposal = QueueProposal(
      bookId: 'book1',
      title: '悪役令嬢',
      chapters: [0],
      label: 'chapter 1',
    );
    container.read(translationQueueProvider);
    await container.read(libraryProposalsProvider).apply(proposal);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final item = container.read(translationQueueProvider).items.single;
    expect(item.status, QueueItemStatus.failed);
    expect(item.message, contains('never read from its file'));
  });

  test('a second tap on Apply changes nothing', () async {
    final old = await db.shelvesDao.createShelf('Old');
    await db.shelvesDao.addToShelf(old, await projectOf('book0'));
    final proposal =
        (await run(LibraryTools.shelvesTool, {
              'shelves': [
                {
                  'name': 'Calm',
                  'add': ['b1'],
                },
                {
                  'name': 'Old',
                  'remove': ['b1'],
                },
              ],
            })).proposal!
            as ShelfProposal;
    final proposals = container.read(libraryProposalsProvider);
    await Future.wait([proposals.apply(proposal), proposals.apply(proposal)]);
    expect(await shelvesOf('book0'), {'Calm'});
    await proposals.undo(proposal);
    expect(await shelvesOf('book0'), {'Old'});
    expect((await db.shelvesDao.getShelves()).map((s) => s.name), ['Old']);
  });

  test('a list the model got wrong is answered, not a failure', () async {
    final one = await run(LibraryTools.titlesTool, {
      'titles': {'book': 'b1', 'title': 'The Farm'},
    });
    expect((one.proposal! as TitleProposal).titles.single.after, 'The Farm');
    for (final tool in [LibraryTools.titlesTool, LibraryTools.shelvesTool]) {
      final wrong = await run(tool, {'titles': 'b1', 'shelves': 'Calm'});
      expect(wrong.isError, isTrue);
      expect(wrong.text, contains('must be a list'));
    }
  });

  test('the agent hands the proposal on with its answer', () async {
    final turns = [
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'a',
            name: LibraryTools.shelvesTool,
            arguments: {
              'shelves': [
                {
                  'name': 'Calm',
                  'add': ['b1'],
                },
              ],
            },
          ),
        ],
      ),
      mpa.ToolTurn(text: 'One shelf for the calm ones.'),
    ];
    final agent = NovelSearchAgent(
      libraryTools: tools,
      search: (query, {cancelToken}) => throw UnimplementedError(),
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async => turns.removeAt(0),
    )..library = tools.books();
    final reply = await agent.ask('sort the calm ones');
    expect(reply.answer, 'One shelf for the calm ones.');
    expect(reply.proposals.single, isA<ShelfProposal>());
  });

  testWidgets('the card shows moves, and unticked lines stay out', (
    tester,
  ) async {
    final proposal = ShelfProposal(
      moves: [
        ShelfMove(projectId: 1, title: 'Farming', shelf: 'Calm'),
        ShelfMove(projectId: 2, title: 'Ghosts', shelf: 'Calm'),
        ShelfMove(projectId: 1, title: 'Farming', shelf: 'Old', remove: true),
      ],
      newShelves: ['Calm'],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: chat,
              builder: (_, _) => SingleChildScrollView(
                child: LibraryProposalCard(
                  proposal: proposal,
                  onImport: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Calm (new shelf)'), findsOneWidget);
    expect(find.text('moved from Old'), findsOneWidget);
    expect(find.text('off Old'), findsOneWidget);
    expect(find.text('2 added'), findsOneWidget);
    await tester.tap(find.text('Ghosts'));
    await tester.pump();
    expect(find.text('1 added'), findsOneWidget);
    expect(proposal.moves[1].chosen, isFalse);
    await tester.tap(find.byKey(const Key('proposal-dismiss')));
    await tester.pump();
    expect(find.text('Not done'), findsOneWidget);
    expect(find.byKey(const Key('proposal-apply')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
