import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/input/domain/syosetu/narou_search_api.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_episode_reader.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_search_agent.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/written_tool_call.dart';
import 'package:honyakuai/features/library_chat/domain/library_book.dart';
import 'package:honyakuai/features/library_chat/domain/library_proposal.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:honyakuai/features/translation/presentation/widgets/find_novel_icon.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/features/translation/presentation/widgets/novel_search_page.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';

import 'helpers/queue_backend.dart';

String _apiBody(List<Map<String, Object?>> novels) => jsonEncode([
  {'allcount': novels.length + 100},
  ...novels,
]);

Map<String, Object?> _novel(String ncode, {int episodes = 400, int end = 0}) =>
    {
      'title': 'タイトル$ncode',
      'ncode': ncode.toUpperCase(),
      'writer': '作者',
      'story': '　スローライフの物語。\n畑を耕す。',
      'genre': 201,
      'keyword': 'R15 異世界転生 スローライフ',
      'general_firstup': '2019-03-02 12:00:00',
      'general_lastup': '2024-05-17 00:00:00',
      'noveltype': 1,
      'end': end,
      'general_all_no': episodes,
      'length': 900000,
      'global_point': 344158,
      'fav_novel_cnt': 77998,
    };

void main() {
  // The scope's Drift streams close on a zero timer when the tree goes;
  // unmounting inside the test lets that timer run before it ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  group('NarouSearchQuery', () {
    test('maps the filters to API parameters', () {
      const query = NarouSearchQuery(
        words: ['スローライフ', '農業'],
        excludeWords: ['ハーレム'],
        tagsOnly: true,
        genres: [201, 202],
        status: 'finished',
        order: 'most_bookmarked',
        minEpisodes: 300,
        reincarnation: false,
        excludePaused: true,
      );
      final params = query.toParameters();
      expect(params['word'], 'スローライフ 農業');
      expect(params['notword'], 'ハーレム');
      expect(params['keyword'], '1');
      expect(params['genre'], '201-202');
      expect(params['type'], 'er');
      expect(params['order'], 'favnovelcnt');
      expect(params['nottensei'], '1');
      expect(params['stop'], '1');
      expect(params['lim'], '100');
      expect(params.containsKey('nocgenre'), isFalse);
    });

    test('R18 queries use nocgenre and not genre', () {
      const query = NarouSearchQuery(
        site: NovelSite.r18,
        genres: [201],
        r18Sites: [2],
      );
      final params = query.toParameters();
      expect(params['nocgenre'], '2');
      expect(params.containsKey('genre'), isFalse);
      expect(params['of'], contains('ng'));
      expect(query.site.apiPath, 'novel18api');
    });
  });

  test('parses API answers and applies the episode range', () {
    final result = NarouSearchApi.parse(
      _apiBody([_novel('n0821go'), _novel('n1111aa', episodes: 20, end: 1)]),
      const NarouSearchQuery(minEpisodes: 100),
    );
    expect(result.total, 102);
    expect(result.novels, hasLength(1));
    final novel = result.novels.single;
    expect(novel.ncode, 'n0821go');
    expect(novel.link, 'https://ncode.syosetu.com/n0821go/');
    expect(novel.finished, isTrue);
    expect(novel.genreName, 'High fantasy');
    expect(novel.keywords, contains('スローライフ'));
    expect(novel.describe(), contains('[narou:n0821go]'));
  });

  group('NovelSearchAgent', () {
    late List<NarouSearchQuery> searched;
    late List<List<mpa.ChatMessage>> sent;

    NovelSearchAgent agentWith(List<mpa.ToolTurn> turns, {bool r18 = false}) {
      var i = 0;
      return NovelSearchAgent(
        includeR18: r18,
        runTurn:
            ({
              required messages,
              required tools,
              requiredTool,
              required maxTokens,
              cancelToken,
            }) async {
              sent.add(List.of(messages));
              return turns[i++];
            },
        search: (query, {cancelToken}) async {
          searched.add(query);
          return NarouSearchApi.parse(
            _apiBody([_novel('n0821go'), _novel('n2222bb')]),
            query,
          );
        },
      );
    }

    setUp(() {
      searched = [];
      sent = [];
    });

    test('searches, then returns the submitted picks with API facts', () async {
      final agent = agentWith([
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'a',
              name: NovelSearchAgent.searchTool,
              arguments: {
                'words': ['スローライフ'],
                'status': 'finished',
              },
            ),
          ],
        ),
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'b',
              name: NovelSearchAgent.submitTool,
              arguments: {
                'search_title': 'Finished slow life',
                'results': [
                  {
                    'site': 'narou',
                    'ncode': 'N0821GO',
                    'english_title': 'Reborn as a High Elf',
                    'summary': 'An elf gets bored.',
                    'tags': ['Slow life'],
                    'why': 'Finished slow life.',
                  },
                  {'site': 'narou', 'ncode': 'n9999zz'},
                ],
              },
            ),
          ],
        ),
      ]);
      final picks = (await agent.ask('finished slow life')).picks!;
      expect(searched.single.words, ['スローライフ']);
      expect(searched.single.status, 'finished');
      expect(picks, hasLength(1));
      expect(picks.single.englishTitle, 'Reborn as a High Elf');
      expect(agent.title, 'Finished slow life');
      expect(agent.toJson()['title'], 'Finished slow life');
      expect(picks.single.novel.episodes, 400);
      // The search result went back to the model.
      final toolResult = sent[1].last;
      expect(toolResult.role, 'tool');
      expect(toolResult.content, contains('[narou:n0821go]'));
    });

    mpa.ToolTurn searchTurn() => mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: 'a',
          name: NovelSearchAgent.searchTool,
          arguments: {
            'words': ['スローライフ'],
          },
        ),
      ],
    );

    String resultsJson(String ncode) => jsonEncode({
      'search_title': 'Farming stories',
      'message': 'Two calm farming stories.',
      'results': [
        {
          'site': 'narou',
          'ncode': ncode,
          'english_title': 'A Quiet Farm',
          'summary': 'Someone grows turnips.',
          'tags': ['Slow life'],
          'why': 'Calm and finished.',
        },
      ],
    });

    test('results written as tags in the reply become cards', () async {
      final agent = agentWith([
        searchTurn(),
        mpa.ToolTurn(
          text:
              'I searched for farming stories.\n\n'
              '<submit_results> ${resultsJson('n0821go')} </\nsubmit_results>',
        ),
      ]);
      final reply = await agent.ask('farming');
      expect(reply.picks!.single.englishTitle, 'A Quiet Farm');
      expect(reply.answer, 'Two calm farming stories.');
      expect(agent.title, 'Farming stories');
    });

    test('a bare or fenced JSON results object becomes cards', () async {
      for (final text in [
        'Here you go:\n```json\n${resultsJson('n0821go')}\n```\nEnjoy!',
        '{"name": "submit_results", "arguments": ${resultsJson('n0821go')}}',
      ]) {
        sent = [];
        final agent = agentWith([searchTurn(), mpa.ToolTurn(text: text)]);
        final reply = await agent.ask('farming');
        expect(reply.picks, hasLength(1), reason: text);
      }
    });

    test('written results that cannot be used ask for the real tool', () async {
      final agent = agentWith([
        searchTurn(),
        mpa.ToolTurn(
          text:
              'Found some.\n<submit_results>${resultsJson('n9999zz')}'
              '</submit_results>',
        ),
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'b',
              name: NovelSearchAgent.submitTool,
              arguments:
                  jsonDecode(resultsJson('n2222bb')) as Map<String, dynamic>,
            ),
          ],
        ),
      ]);
      final reply = await agent.ask('farming');
      expect(reply.picks!.single.novel.ncode, 'n2222bb');
      expect(sent.last.last.role, 'user');
      expect(sent.last.last.content, contains('Call the submit_results tool'));
    });

    test('a cut-off written block is hidden from the answer', () {
      final found = WrittenToolCall.find(
        'Some picks.\n<submit_results> {"results": [{"ncode": "n1',
        NovelSearchAgent.submitTool,
        looksLikeArguments: (o) => o['results'] is List,
      )!;
      expect(found.arguments, isNull);
      expect(found.rest, 'Some picks.');
      expect(
        WrittenToolCall.find(
          'A plain answer with {braces} in it.',
          NovelSearchAgent.submitTool,
          looksLikeArguments: (o) => o['results'] is List,
        ),
        isNull,
      );
    });

    test('refuses 18+ searches while they are off', () async {
      final agent = agentWith([
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'a',
              name: NovelSearchAgent.searchTool,
              arguments: {
                'site': 'r18',
                'words': ['x'],
              },
            ),
          ],
        ),
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'b',
              name: NovelSearchAgent.submitTool,
              arguments: {'results': []},
            ),
          ],
        ),
      ]);
      final picks = (await agent.ask('anything')).picks!;
      expect(searched, isEmpty);
      expect(picks, isEmpty);
      expect(sent[1].last.content, contains('18+ sites are off'));
    });

    test('tells the model the library once, then only changes', () async {
      mpa.ToolTurn search(String id) => mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: id,
            name: NovelSearchAgent.searchTool,
            arguments: {
              'words': ['スローライフ'],
            },
          ),
        ],
      );
      mpa.ToolTurn submit(String id) => mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: id,
            name: NovelSearchAgent.submitTool,
            arguments: {'search_title': 'Slow life', 'results': []},
          ),
        ],
      );
      final agent = agentWith([
        search('a'),
        submit('b'),
        submit('c'),
        submit('d'),
        submit('e'),
      ]);
      agent.library = const [
        LibraryBook(
          id: 'elf',
          code: 'narou:n0821go',
          title: 'ハイエルフ',
          englishTitle: 'Reborn as a High Elf',
          shelves: ['Favourites'],
        ),
      ];
      await agent.ask('slow life');
      final first = sent.first.last.content;
      expect(first, contains('Books in my library:\nb1 narou:n0821go 「ハイエルフ」'));
      expect(first, contains('(Reborn as a High Elf); shelves: Favourites)'));
      // Search results mark the owned novel on its first line only.
      final results = sent[1].last.content;
      expect(
        results,
        contains('[narou:n0821go] タイトルn0821go / 作者 (already in my library)'),
      );
      expect(results, isNot(contains('[narou:n2222bb] タイトルn2222bb / 作者 (')));

      // Nothing changed: no library note.
      await agent.ask('more');
      expect(sent.last.last.content, isNot(contains('library')));

      // A novel added and one removed: only those are told.
      agent.library = const [
        LibraryBook(id: 'farm', code: 'narou:n2222bb', title: '農業'),
      ];
      await agent.ask('again');
      final changed = sent.last.last.content;
      expect(
        changed,
        contains('Now also in my library:\nb2 narou:n2222bb 「農業」)'),
      );
      expect(changed, contains('No longer in my library: b1)'));

      // Read since: the book is told again, under the same name.
      agent.library = const [
        LibraryBook(
          id: 'farm',
          code: 'narou:n2222bb',
          title: '農業',
          reading: ReadingState.finished,
        ),
      ];
      await agent.ask('and now');
      expect(
        sent.last.last.content,
        contains('Changed in my library:\nb2 narou:n2222bb 「農業」; finished)'),
      );

      // A restored search remembers what it was told.
      final restored = agentWith([submit('x')])
        ..library = agent.library
        ..restore(agent.toJson());
      sent.clear();
      await restored.ask('once more');
      expect(sent.single.last.content, isNot(contains('library')));
    });

    test('a failed request leaves no half exchange behind', () async {
      var calls = 0;
      final agent = NovelSearchAgent(
        runTurn:
            ({
              required messages,
              required tools,
              requiredTool,
              required maxTokens,
              cancelToken,
            }) async {
              calls++;
              throw Exception('down');
            },
        search: (query, {cancelToken}) async =>
            const NarouSearchResult(total: 0, novels: []),
      );
      await expectLater(agent.ask('x'), throwsException);
      expect(agent.hasConversation, isTrue); // only the system message
      expect(calls, 1);
    });
  });

  test('novels carry when they started and their latest chapter', () {
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    expect(novel.firstPublished, DateTime(2019, 3, 2, 12));
    expect(
      novel.describe(),
      contains('started 2019-03-02; latest chapter 2024-05-17'),
    );
    expect(
      novelDatesLabel(novel),
      'Started Mar 2019 · Last chapter 17 May 2024',
    );
    final stored = FoundNovel.fromStored(novel.toJson())!;
    expect(stored.firstPublished, novel.firstPublished);
    expect(const NarouSearchQuery().toParameters()['of'], contains('gf'));
  });

  test('the chat hears of every book, its shelves and how far it is read', () {
    Book book(
      String id,
      String title,
      String? url, {
      String? english,
      int project = 1,
      String? place,
      String? status,
    }) => Book(
      id: id,
      title: title,
      translatedTitle: english,
      language: 'ja',
      readAsIs: false,
      sourceUrl: url,
      projectId: project,
      readingPlace: place,
      storyStatus: status,
      createdAt: DateTime(2026),
      lastAccessedAt: DateTime(2026),
    );
    Project project(int id, String name) =>
        Project(id: id, name: name, createdAt: DateTime(2026));
    String at(int chapter) => '{"chapter":"c1","chapterIndex":$chapter}';
    final library = libraryBooksOf(
      [
        book(
          '1',
          'ハイエルフ',
          'https://ncode.syosetu.com/n0821go/',
          english: 'Elf',
          place: at(9),
          status: 'ongoing',
        ),
        book('2', '夜', 'https://novel18.syosetu.com/N1234AB/', project: 2),
        book(
          '3',
          'カクヨム',
          'https://kakuyomu.jp/works/1177354054881165840',
          project: 3,
          place: at(2),
        ),
        book('4', 'EPUB', null, project: 4, place: at(9), status: 'finished'),
        book('5', 'EPUB 2', null, project: 4),
      ],
      projects: [project(4, 'Two files')],
      shelves: [
        Shelf(id: 7, name: 'Best', position: 0, createdAt: DateTime(2026)),
      ],
      seriesByShelf: {
        7: {1, 4},
      },
      counts: {
        for (final id in ['1', '2', '3', '4', '5'])
          id: (stored: 10, translated: 0, read: 0),
      },
    );
    expect(library.map((b) => b.describe()), [
      'narou:n0821go 「ハイエルフ」 (Elf); shelves: Best; caught up',
      'r18:n1234ab 「夜」',
      'kakuyomu:1177354054881165840 「カクヨム」; reading',
      '「EPUB」; series: Two files; shelves: Best; finished',
      '「EPUB 2」; series: Two files; shelves: Best',
    ]);
  });

  testWidgets('a result card says when the novel is in the library', (
    tester,
  ) async {
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelPickCard(
            rank: 1,
            pick: NovelPick(
              novel: novel,
              englishTitle: 'Elf',
              summary: '',
              tags: const [],
              why: '',
            ),
            inLibrary: true,
            onImport: () {},
          ),
        ),
      ),
    );
    expect(find.text('In library'), findsOneWidget);
    expect(find.text('Import'), findsNothing);
  });

  testWidgets('a result card fits a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    String? imported;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              NovelPickCard(
                rank: 1,
                pick: NovelPick(
                  novel: novel,
                  englishTitle:
                      "I Was Reborn as a High Elf, but I Got Bored of the "
                      'Slow Life After 120 Years',
                  summary: 'A high elf leaves the forest to see the world.',
                  tags: ['Isekai reincarnation', 'Slow life', 'Male lead'],
                  why: 'Finished, long, and centred on slow life.',
                ),
                onImport: () => imported = novel.link,
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Import'));
    expect(imported, 'https://ncode.syosetu.com/n0821go/');
    // A tap on the card only closes the keyboard; the "original" line
    // shows and hides the Japanese.
    await tester.tap(find.textContaining('I Was Reborn'));
    await tester.pump();
    expect(find.textContaining('スローライフの物語'), findsNothing);
    await tester.tap(find.text('Tap for the original'));
    await tester.pump();
    expect(find.textContaining('スローライフの物語'), findsOneWidget);
    await tester.tap(find.text('Tap to hide the original'));
    await tester.pump();
    expect(find.textContaining('スローライフの物語'), findsNothing);
  });

  testWidgets('result card buttons sit side by side on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    for (final done in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                NovelPickCard(
                  key: ValueKey(done),
                  rank: 1,
                  pick: NovelPick(
                    novel: novel,
                    englishTitle: 'High Elf',
                    summary: '',
                    tags: const [],
                    why: '',
                  ),
                  onImport: () {},
                  onReference: () {},
                  attached: done,
                  imported: done,
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final reference = tester.getRect(
        find.byKey(const Key('reference-n0821go')),
      );
      final import = tester.getRect(find.byKey(const Key('import-n0821go')));
      expect(import.center.dy, reference.center.dy);
      expect(reference.right, lessThanOrEqualTo(import.left));
      expect(find.text(done ? 'Attached' : 'Reference'), findsOneWidget);
      expect(find.text(done ? 'Imported' : 'Import'), findsOneWidget);
    }
  });

  testWidgets('a result card follows its import in the chat', (tester) async {
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    final pick = NovelPick(
      novel: novel,
      englishTitle: 'High Elf',
      summary: '',
      tags: const [],
      why: '',
    );
    final opened = <String>[];
    final shown = <int>[];
    Future<void> pump(WebNovelImport job) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              NovelPickCard(
                rank: 1,
                pick: pick,
                onImport: () {},
                importJob: job,
                onShowImport: (j) => shown.add(j.id),
                onOpenBook: opened.add,
              ),
            ],
          ),
        ),
      ),
    );
    // Another novel's import is not this card's.
    expect(
      importOfNovel([
        WebNovelImport(id: 1, label: 'https://ncode.syosetu.com/n9999zz/'),
      ], novel),
      isNull,
    );
    final running = importOfNovel([
      WebNovelImport(id: 1, label: novel.link),
      WebNovelImport(
        id: 2,
        label: novel.link,
        progress: const SyosetuImportProgress('episodes', 3, 10, 'Chapter 4'),
      ),
    ], novel)!;
    expect(running.id, 2);

    await pump(running);
    expect(find.text('Importing: 3 of 10 chapters'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Details'));
    expect(shown, [2]);

    await pump(
      running.copyWith(stage: WebNovelImportStage.done, bookId: 'book-1'),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Imported'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-book-n0821go')));
    expect(opened, ['book-1']);
  });

  testWidgets('the search screen fits a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [novelSearchStoreProvider.overrideWithValue(_MemoryStore())],
        child: const MaterialApp(home: NovelSearchPage()),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.text('Find something to read, or ask about your books.'),
      findsOneWidget,
    );
    // The 18+ switch lives in Settings, not in the top bar.
    expect(find.text('18+'), findsNothing);
    await unmount(tester);
  });

  test('a search is saved and comes back with its conversation', () async {
    final store = _MemoryStore();
    final novel = NarouSearchApi.parse(
      _apiBody([_novel('n0821go')]),
      const NarouSearchQuery(),
    ).novels.single;
    final pick = NovelPick(
      novel: novel,
      englishTitle: 'Reborn as a High Elf',
      summary: 'An elf gets bored.',
      tags: const ['Slow life'],
      why: 'Fits.',
    );
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async => throw UnimplementedError(),
      search: (query, {cancelToken}) async => throw UnimplementedError(),
    );
    agent.restore({
      'messages': [
        mpa.ChatMessage(role: 'system', content: 'sys').toJson(),
        mpa.ChatMessage(role: 'user', content: 'slow life').toJson(),
      ],
      'seen': [novel.toJson()],
    });
    store.searches['search-1'] = {
      'updatedAt': '2026-11-10T10:00:00',
      'rounds': [
        {'request': 'villainess romance', 'picks': []},
      ],
    };
    store.searches['search-2'] = {
      'updatedAt': '2026-11-16T10:00:00',
      'title': 'Slow-life isekai',
      'rounds': [
        {
          'request': 'slow life',
          'picks': [pick.toJson()],
        },
      ],
      'imported': [novel.link],
      'agent': agent.toJson(),
    };

    final search = NovelSearch(search: NarouSearchApi().search, store: store);
    await Future<void>.delayed(Duration.zero);
    expect(search.rounds.single.request, 'slow life');
    final restored = search.picks!.single;
    expect(restored.englishTitle, 'Reborn as a High Elf');
    expect(restored.novel.episodes, 400);
    expect(restored.novel.link, novel.link);
    expect(search.isImported(restored), isTrue);

    expect(search.currentId, 'search-2');
    // The model's name for a search, else its first request.
    expect(search.saved.map((x) => x.title), [
      'Slow-life isekai',
      'villainess romance',
    ]);

    // Another search opens without touching this one.
    await search.open('search-1');
    expect(search.rounds.single.request, 'villainess romance');
    expect(search.isImported(restored), isFalse);
    await search.open('search-2');
    expect(search.picks!.single.englishTitle, 'Reborn as a High Elf');

    // A new search leaves the open one saved.
    search.startNew();
    expect(search.rounds, isEmpty);
    expect(search.currentId, isNull);
    expect(store.searches.keys, containsAll(['search-1', 'search-2']));

    await search.delete('search-1');
    expect(store.searches.keys, ['search-2']);
    expect(search.saved.single.id, 'search-2');
  });

  test('earlier search results are dropped for the next request', () async {
    final sent = <List<mpa.ChatMessage>>[];
    var turn = 0;
    final turns = [
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'a',
            name: NovelSearchAgent.searchTool,
            arguments: {
              'words': ['スローライフ'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'b',
            name: NovelSearchAgent.submitTool,
            arguments: {
              'results': [
                {'site': 'narou', 'ncode': 'n0821go'},
              ],
            },
          ),
        ],
      ),
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c',
            name: NovelSearchAgent.submitTool,
            arguments: {
              'results': [
                {'site': 'narou', 'ncode': 'n0821go'},
              ],
            },
          ),
        ],
      ),
    ];
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async {
            sent.add(List.of(messages));
            return turns[turn++];
          },
      search: (query, {cancelToken}) async =>
          NarouSearchApi.parse(_apiBody([_novel('n0821go')]), query),
    );
    await agent.ask('slow life');
    final picks = (await agent.ask('only finished')).picks!;
    expect(picks.single.novel.ncode, 'n0821go');
    final searchResult = sent.last.firstWhere((m) => m.role == 'tool');
    expect(searchResult.content, startsWith('(Results of an earlier request'));
    expect(searchResult.content, isNot(contains('Synopsis')));
  });

  test('a new search marks novels from earlier requests', () async {
    mpa.ToolTurn search(String id) => mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: id,
          name: NovelSearchAgent.searchTool,
          arguments: {
            'words': ['スローライフ'],
          },
        ),
      ],
    );
    mpa.ToolTurn submit(String id) => mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: id,
          name: NovelSearchAgent.submitTool,
          arguments: {
            'results': [
              {'site': 'narou', 'ncode': 'n0821go'},
            ],
          },
        ),
      ],
    );
    final turns = [search('a'), submit('b'), search('c'), submit('d')];
    final sent = <List<mpa.ChatMessage>>[];
    var turn = 0;
    var searches = 0;
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async {
            sent.add(List.of(messages));
            return turns[turn++];
          },
      search: (query, {cancelToken}) async => NarouSearchApi.parse(
        _apiBody([
          _novel('n0821go'),
          _novel('n2222bb'),
          if (searches++ > 0) _novel('n3333cc'),
        ]),
        query,
      ),
    );
    await agent.ask('slow life');
    final first = sent.last.lastWhere((m) => m.role == 'tool').content;
    expect(first, isNot(contains('earlier')));

    await agent.ask('also newer ones');
    final tools = sent.last.where((m) => m.role == 'tool').toList();
    // The first request's results are gone from the conversation.
    expect(tools.first.content, startsWith('(Results of an earlier request'));
    String line(String ncode) => tools.last.content
        .split('\n')
        .firstWhere((l) => l.startsWith('[narou:$ncode]'));
    expect(line('n0821go'), endsWith(NovelSearchAgent.pickedMark));
    expect(line('n2222bb'), endsWith(NovelSearchAgent.shownMark));
    expect(line('n3333cc'), isNot(contains('earlier')));
  });

  test('results shortened by an older build are dropped too', () async {
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async => mpa.ToolTurn(text: 'It is a slow-life story.'),
      search: (query, {cancelToken}) async =>
          const NarouSearchResult(total: 0, novels: []),
    );
    agent.restore({
      'messages': [
        mpa.ChatMessage(role: 'system', content: 'prompt').toJson(),
        mpa.ChatMessage(role: 'user', content: 'slow life').toJson(),
        mpa.ChatMessage(
          role: 'assistant',
          content: '',
          toolCalls: [
            mpa.ToolCall(
              id: 'a',
              name: NovelSearchAgent.searchTool,
              arguments: const {},
            ),
          ],
        ).toJson(),
        mpa.ChatMessage.toolResult(
          toolCallId: 'a',
          content:
              '(Earlier results, shortened:)\n'
              '[narou:n0821go] 長いタイトル / 作者\n'
              '[r18:n2222bb] 別のタイトル / 作者',
        ).toJson(),
      ],
    });
    await agent.ask('is the first one dark?');
    final result = (agent.toJson()['messages'] as List)
        .cast<Map<String, dynamic>>()
        .map(mpa.ChatMessage.fromJson)
        .firstWhere((m) => m.role == 'tool');
    expect(result.content, startsWith('(Results of an earlier request'));
  });

  test('results are dropped as soon as the reply is in', () async {
    final turns = [
      mpa.ToolTurn(
        inputTokens: 1000,
        outputTokens: 50,
        toolCalls: [
          mpa.ToolCall(
            id: 'a',
            name: NovelSearchAgent.searchTool,
            arguments: {
              'words': ['スローライフ'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(
        inputTokens: 5000,
        outputTokens: 50,
        toolCalls: [
          mpa.ToolCall(
            id: 'b',
            name: NovelSearchAgent.submitTool,
            arguments: {
              'results': [
                {'site': 'narou', 'ncode': 'n0821go'},
              ],
            },
          ),
        ],
      ),
    ];
    var turn = 0;
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async => turns[turn++],
      search: (query, {cancelToken}) async => NarouSearchApi.parse(
        _apiBody([_novel('n0821go'), _novel('n2222bb')]),
        query,
      ),
    );
    await agent.ask('slow life');
    final saved = (agent.toJson()['messages'] as List)
        .cast<Map<String, dynamic>>()
        .map(mpa.ChatMessage.fromJson);
    final result = saved.firstWhere((m) => m.role == 'tool');
    expect(result.content, startsWith('(Results of an earlier request'));
    expect(result.content, isNot(contains('Synopsis')));
    // The meter shows the shortened conversation, not the last turn's count.
    final usage = agent.contextUsage(100000)!;
    expect(usage.reported, isTrue);
    expect(usage.used, lessThan(5050));
  });

  testWidgets('the chat keeps earlier results, folded', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final novels = NarouSearchApi.parse(
      _apiBody([_novel('n0821go'), _novel('n2222bb')]),
      const NarouSearchQuery(),
    ).novels;
    Map<String, dynamic> pick(FoundNovel n, String title) => NovelPick(
      novel: n,
      englishTitle: title,
      summary: '',
      tags: const [],
      why: '',
    ).toJson();
    final store = _MemoryStore();
    store.searches['search-1'] = {
      'updatedAt': '2026-11-16T10:00:00',
      'rounds': [
        {
          'request': 'slow life',
          'picks': [pick(novels[0], 'Old answer')],
        },
        {
          'request': 'only finished',
          'picks': [pick(novels[1], 'New answer')],
        },
      ],
    };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [novelSearchStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: NovelSearchPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Both messages, in order, as chat bubbles.
    expect(find.text('slow life'), findsOneWidget);
    expect(find.text('only finished'), findsOneWidget);
    expect(find.byKey(const ValueKey('narou:n2222bb')), findsOneWidget);
    // The older answer's cards are folded under a summary.
    expect(find.text('1 result'), findsOneWidget);
    expect(find.byKey(const ValueKey('narou:n0821go')), findsNothing);
    await tester.tap(find.text('1 result'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('narou:n0821go')), findsOneWidget);

    // Reference attaches a novel as a chip above the input.
    await tester.tap(find.byKey(const Key('reference-n2222bb')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attached-n2222bb')), findsOneWidget);
    expect(find.text('Attached'), findsOneWidget);
    // With nothing written yet, novels like it are one more tap away.
    expect(find.text('More like this'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Is it finished?');
    await tester.pump();
    expect(find.text('More like this'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a reply with results leaves the sent message where it was', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ncodes = [
      'n1111aa',
      'n2222bb',
      'n3333cc',
      'n4444dd',
      'n5555ee',
      'n6666ff',
      'n7777gg',
    ];
    final novels = NarouSearchApi.parse(
      _apiBody([for (final n in ncodes) _novel(n)]),
      const NarouSearchQuery(),
    ).novels;
    final store = _MemoryStore();
    store.searches['search-1'] = {
      'updatedAt': '2026-11-16T10:00:00',
      'rounds': [
        {
          'request': 'slow life',
          'picks': [
            for (final n in novels.take(4))
              NovelPick(
                novel: n,
                englishTitle: 'Old ${n.ncode}',
                summary: 'A long summary of the story. ' * 6,
                tags: const ['Slow life'],
                why: 'Fits.',
              ).toJson(),
          ],
        },
      ],
      'agent': {
        'messages': [
          mpa.ChatMessage(role: 'system', content: 'sys').toJson(),
          mpa.ChatMessage(role: 'user', content: 'slow life').toJson(),
          mpa.ChatMessage(role: 'assistant', content: 'Here.').toJson(),
        ],
        'seen': [for (final n in novels) n.toJson()],
      },
    };
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'r',
            name: NovelSearchAgent.submitTool,
            arguments: {
              'search_title': 'Slow life',
              'message': 'Here are some that fit. ' * 6,
              'results': [
                for (final n in ncodes.skip(2))
                  {
                    'site': 'narou',
                    'ncode': n,
                    'english_title': 'New $n',
                    'summary': 'A long summary of the story. ' * 6,
                    'tags': ['Slow life'],
                    'why': 'Fits.',
                  },
              ],
            },
          ),
        ],
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          novelSearchStoreProvider.overrideWithValue(store),
          aiServiceProvider.overrideWith(
            (ref) => AIService(
              apiKey: 'k',
              provider: AIProvider.openai,
              model: 'm',
              backend: backend,
            ),
          ),
        ],
        child: const MaterialApp(home: NovelSearchPage()),
      ),
    );
    await tester.pumpAndSettle();

    backend.hold = Completer<void>();
    await tester.enterText(find.byType(TextField), 'only finished');
    await tester.pump(); // the send button enables with the text
    await tester.tap(find.byTooltip('Send message'));
    // A spinner turns while the reply comes, so the screen never settles.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // The sent message is pinned near the top while the reply comes.
    final pinned = tester.getTopLeft(find.text('only finished')).dy;
    expect(pinned, lessThan(150));

    backend.hold!.complete();
    await tester.pumpAndSettle();
    final search = ProviderScope.containerOf(
      tester.element(find.byType(NovelSearchPage)),
    ).read(novelSearchProvider);
    expect(search.rounds.map((r) => r.request), ['slow life', 'only finished']);
    expect(search.rounds.last.picks, hasLength(5));
    expect(tester.takeException(), isNull);

    // The reply's results come in under the message without moving it: the
    // view does not land at the end of the chat.
    expect(find.text('only finished'), findsOneWidget);
    expect(tester.getTopLeft(find.text('only finished')).dy, pinned);
    await unmount(tester);
  });

  test('a question is answered in words after reading an episode', () async {
    final sent = <List<mpa.ChatMessage>>[];
    final read = <int>[];
    var turn = 0;
    final turns = [
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'a',
            name: NovelSearchAgent.searchTool,
            arguments: {
              'words': ['スローライフ'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'b',
            name: NovelSearchAgent.submitTool,
            arguments: {
              'search_title': 'Slow life',
              'results': [
                {'site': 'narou', 'ncode': 'n0821go'},
              ],
            },
          ),
        ],
      ),
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c',
            name: NovelSearchAgent.readTool,
            arguments: {'site': 'narou', 'ncode': 'n0821go', 'part': 'chapter'},
          ),
          mpa.ToolCall(
            id: 'd',
            name: NovelSearchAgent.readTool,
            arguments: {'ncode': 'n0821go', 'part': 'details'},
          ),
        ],
      ),
      mpa.ToolTurn(
        text: 'It stays light: the first episode is a calm farm day.',
      ),
    ];
    final agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) async {
            sent.add(List.of(messages));
            return turns[turn++];
          },
      search: (query, {cancelToken}) async =>
          NarouSearchApi.parse(_apiBody([_novel('n0821go')]), query),
      readEpisode: (novel, episode) async {
        read.add(episode);
        return (title: '第一話', text: '畑を耕した。');
      },
    );
    await agent.ask('slow life');
    final reply = await agent.ask('About n0821go: does it get dark?');
    expect(reply.picks, isNull);
    expect(reply.answer, startsWith('It stays light'));
    expect(read, [1]);
    final results = sent.last.where((m) => m.role == 'tool').toList();
    expect(results[results.length - 2].content, contains('畑を耕した'));
    expect(results.last.content, contains('Synopsis: スローライフの物語。 畑を耕す。'));
  });

  test('episode text drops ruby readings and keeps paragraphs', () {
    final text = NovelEpisodeReader.episodeText(
      '<div class="p-novel__text"><p>　<ruby>魔法<rp>(</rp><rt>まほう</rt>'
      '<rp>)</rp></ruby>を使う。</p><p><br></p><p>「はい」</p></div>',
    );
    expect(text, '魔法を使う。\n\n「はい」');
  });

  test(
    'a vague request gets a clarifying question with quick replies',
    () async {
      final agent = NovelSearchAgent(
        runTurn:
            ({
              required messages,
              required tools,
              requiredTool,
              required maxTokens,
              cancelToken,
            }) async {
              expect(
                tools.map((t) => t.name),
                contains(NovelSearchAgent.clarifyTool),
              );
              return mpa.ToolTurn(
                toolCalls: [
                  mpa.ToolCall(
                    id: 'q',
                    name: NovelSearchAgent.clarifyTool,
                    arguments: {
                      'question': 'What kind of story?',
                      'options': ['Fantasy', 'Romance', ''],
                    },
                  ),
                ],
              );
            },
        search: (query, {cancelToken}) async => throw UnimplementedError(),
      );
      final reply = await agent.ask('something good');
      expect(reply.picks, isNull);
      expect(reply.answer, 'What kind of story?');
      expect(reply.options, ['Fantasy', 'Romance']);
    },
  );

  test('rounds keep quick replies and attached novels when saved', () {
    final round = NovelSearchRound('is it dark?')
      ..answer = 'No.'
      ..options = ['Thanks']
      ..attached = ['Reborn as a High Elf'];
    final back = NovelSearchRound.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(round.toJson()))),
    );
    expect(back.request, 'is it dark?');
    expect(back.answer, 'No.');
    expect(back.options, ['Thanks']);
    expect(back.attached, ['Reborn as a High Elf']);
    // Searches saved before the chat still load.
    final old = NovelSearchRound.fromJson({'request': 'x', 'picks': []});
    expect(old.picks, isEmpty);
    expect(old.options, isEmpty);
    expect(old.attached, isEmpty);
  });

  test(
    'a library book is described to the search and kept on failure',
    () async {
      const book = LibraryBookContext(
        title: 'Reborn as a High Elf',
        originalTitle: 'ハイエルフに転生',
        site: 'Syosetu',
        code: 'n0821go',
        synopsis: 'An elf gets bored.',
        tags: ['Slow life', 'Elves'],
      );
      final text = book.describe();
      expect(text, contains('"Reborn as a High Elf"'));
      expect(text, contains('ハイエルフに転生'));
      expect(text, contains('on Syosetu, code n0821go'));
      expect(text, contains('Synopsis: An elf gets bored.'));
      expect(text, contains('Tags: Slow life, Elves.'));

      final search = NovelSearch(
        search: NarouSearchApi().search,
        store: _MemoryStore(),
      );
      await Future<void>.delayed(Duration.zero);
      search.attachBook(book);
      search.attachBook(book);
      expect(search.attachedBooks, hasLength(1));

      // Without a model the message fails; the book stays attached for the
      // next try.
      await search.send('Is it finished?', ai: null);
      expect(search.failedText, 'Is it finished?');
      expect(search.attachedBooks.single.title, 'Reborn as a High Elf');

      // A new chat can take the attachments along, or start empty.
      search.startNew(keepAttachments: true);
      expect(search.attachedBooks.single.title, 'Reborn as a High Elf');
      search.startNew();
      expect(search.attachedBooks, isEmpty);
    },
  );

  test('what is decided while a reply comes is told with the next', () async {
    final backend = QueueBackend([
      mpa.ToolTurn(text: 'A1'),
      mpa.ToolTurn(text: 'A2'),
    ])..hold = Completer();
    final ai = AIService(
      apiKey: 'k',
      provider: AIProvider.openai,
      model: 'm',
      backend: backend,
    );
    final search = NovelSearch(search: (_, {cancelToken}) async => throw '');
    ImportProposal proposal(String title, ProposalState state) =>
        ImportProposal(link: '', title: title, site: NovelSite.narou)
          ..state = state;
    search.proposalChanged(proposal('One', ProposalState.applied));
    final reply = search.send('first', ai: ai);
    await pumpEventQueue();
    search.proposalChanged(proposal('Two', ProposalState.dismissed));
    backend.hold!.complete();
    await reply;
    await search.send('second', ai: ai);
    expect(backend.requests.first.last.content, contains('importing "One"'));
    final second = backend.requests.last.last.content;
    expect(second, contains('turned down importing "Two"'));
    expect(second, isNot(contains('"One"')));
  });

  test('saves of one search at a time, the newest last', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final docs = await Directory.systemTemp.createTemp('novel_searches');
    addTearDown(() => docs.delete(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (_) async => docs.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = FileNovelSearchStore();
    await Future.wait([
      for (var i = 0; i < 20; i++)
        store.save('search-1', {'n': i, 'text': 'x' * (20000 - i * 900)}),
    ]);
    expect((await store.load('search-1'))!['n'], 19);
  });

  group('editing a message', () {
    AIService service(QueueBackend backend) => AIService(
      apiKey: 'k',
      provider: AIProvider.openai,
      model: 'm',
      backend: backend,
    );
    mpa.ToolTurn say(String text) => mpa.ToolTurn(text: text);
    List<String> userTexts(List<mpa.ChatMessage> messages) => [
      for (final m in messages)
        if (m.role == 'user') m.content.split('\n\n').first,
    ];

    test('the agent forgets a request and what followed it', () async {
      final backend = QueueBackend([say('A1'), say('A2'), say('A3')]);
      final ai = service(backend);
      final agent = NovelSearchAgent(
        runTurn:
            ({
              required messages,
              required tools,
              requiredTool,
              required maxTokens,
              cancelToken,
            }) => ai.runToolTurn(
              messages: messages,
              tools: tools,
              maxTokens: maxTokens,
            ),
        search: (query, {cancelToken}) async => throw UnimplementedError(),
      );
      await agent.ask('first');
      await agent.ask('second');
      expect(agent.requestCount, 2);

      // Saved and restored, the requests are still known.
      final copy = NovelSearchAgent(
        runTurn: agent.runTurn,
        search: agent.search,
      )..restore(agent.toJson());
      expect(copy.requestCount, 2);

      expect(agent.rewindTo(2), isFalse);
      expect(agent.rewindTo(1), isTrue);
      await agent.ask('second, edited');
      expect(userTexts(backend.requests.last), ['first', 'second, edited']);
      expect(
        backend.requests.last
            .where((m) => m.role == 'assistant')
            .map((m) => m.content),
        ['A1'],
      );
    });

    test('searches saved before requests were tracked can be edited', () {
      final agent = NovelSearchAgent(
        runTurn:
            ({
              required messages,
              required tools,
              requiredTool,
              required maxTokens,
              cancelToken,
            }) async => throw UnimplementedError(),
        search: (query, {cancelToken}) async => throw UnimplementedError(),
      );
      agent.restore({
        'messages': [
          mpa.ChatMessage(role: 'system', content: 'sys').toJson(),
          mpa.ChatMessage(role: 'user', content: 'slow life').toJson(),
          mpa.ChatMessage(role: 'assistant', content: '').toJson(),
          mpa.ChatMessage(
            role: 'user',
            content: 'Use search_novels to search, then answer.',
          ).toJson(),
          mpa.ChatMessage(role: 'assistant', content: 'Here.').toJson(),
          mpa.ChatMessage(role: 'user', content: 'only finished').toJson(),
          mpa.ChatMessage(role: 'assistant', content: 'Done.').toJson(),
        ],
      });
      // The nudge is not a request.
      expect(agent.requestCount, 2);
      expect(agent.rewindTo(1), isTrue);
      expect(agent.toJson()['messages'], hasLength(5));
    });

    test('an edit replaces the chat from that message on', () async {
      final backend = QueueBackend([
        say('A1'),
        say('A2'),
        say('A3'),
        say('A4'),
      ]);
      final ai = service(backend);
      final store = _MemoryStore();
      final search = NovelSearch(search: NarouSearchApi().search, store: store);
      await Future<void>.delayed(Duration.zero);
      final novel = NarouSearchApi.parse(
        _apiBody([_novel('n0821go')]),
        const NarouSearchQuery(),
      ).novels.single;
      search.attach(
        NovelPick(
          novel: novel,
          englishTitle: 'Reborn as a High Elf',
          summary: '',
          tags: const [],
          why: '',
        ),
      );
      await search.send('Is it finished?', ai: ai);
      await search.send('Any like it?', ai: ai);
      await search.send('Shorter ones?', ai: ai);
      expect(search.rounds, hasLength(3));
      expect(search.canEdit, isTrue);

      await search.edit(1, 'Any with a sad ending?', ai: ai);
      expect(search.rounds.map((r) => r.request), [
        'Is it finished?',
        'Any with a sad ending?',
      ]);
      expect(search.rounds.last.answer, 'A4');
      expect(userTexts(backend.requests.last), [
        'Is it finished?',
        'Any with a sad ending?',
      ]);

      // Editing the first message keeps the novel it was about.
      backend.turns.add(say('A5'));
      await search.edit(0, 'Is it long?', ai: ai);
      expect(search.rounds.single.request, 'Is it long?');
      expect(search.rounds.single.attached, ['Reborn as a High Elf']);
      final sent = backend.requests.last
          .where((m) => m.role == 'user')
          .single
          .content;
      expect(sent, startsWith('Is it long?'));
      expect(sent, contains('(Attached: "Reborn as a High Elf"'));
      // The saved chat is the edited one.
      final saved = store.searches[search.currentId]!;
      expect((saved['rounds'] as List).single['request'], 'Is it long?');
    });

    test('a failed edit puts the chat back as it was', () async {
      final backend = QueueBackend(
        [say('A1'), say('A2')],
        failures: {2: Exception('offline')},
      );
      final ai = service(backend);
      final search = NovelSearch(
        search: NarouSearchApi().search,
        store: _MemoryStore(),
      );
      await Future<void>.delayed(Duration.zero);
      await search.send('first', ai: ai);
      await search.send('second', ai: ai);

      await search.edit(0, 'first, edited', ai: ai);
      expect(search.rounds.map((r) => r.request), ['first', 'second']);
      expect(search.rounds.map((r) => r.answer), ['A1', 'A2']);
      expect(search.failedEdit, (index: 0, text: 'first, edited'));
      expect(search.error, contains('offline'));

      // The conversation the model sees is whole again too.
      backend.turns.add(say('A3'));
      await search.send('third', ai: ai);
      expect(userTexts(backend.requests.last), ['first', 'second', 'third']);
    });

    testWidgets('long-press a message to edit it, Cancel to leave', (
      tester,
    ) async {
      final store = _MemoryStore();
      store.searches['search-1'] = {
        'updatedAt': '2026-11-16T10:00:00',
        'rounds': [
          {'request': 'slow life', 'answer': 'Here are some.'},
          {'request': 'only finished', 'answer': 'Fewer.'},
        ],
        'agent': {
          'messages': [
            mpa.ChatMessage(role: 'system', content: 'sys').toJson(),
            mpa.ChatMessage(role: 'user', content: 'slow life').toJson(),
            mpa.ChatMessage(
              role: 'assistant',
              content: 'Here are some.',
            ).toJson(),
            mpa.ChatMessage(role: 'user', content: 'only finished').toJson(),
            mpa.ChatMessage(role: 'assistant', content: 'Fewer.').toJson(),
          ],
        },
      };
      final backend = QueueBackend([say('Many.')]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            novelSearchStoreProvider.overrideWithValue(store),
            aiServiceProvider.overrideWith((ref) => service(backend)),
          ],
          child: const MaterialApp(home: NovelSearchPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('slow life'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cancel-edit')), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'slow life');

      await tester.tap(find.byKey(const Key('cancel-edit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cancel-edit')), findsNothing);
      expect(field.controller!.text, '');

      await tester.longPress(find.text('only finished'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'long ones');
      await tester.tap(find.byTooltip('Save edit'));
      await tester.pumpAndSettle();
      final search = ProviderScope.containerOf(
        tester.element(find.byType(NovelSearchPage)),
      ).read(novelSearchProvider);
      expect(search.rounds.map((r) => r.request), ['slow life', 'long ones']);
      expect(search.rounds.last.answer, 'Many.');
      expect(find.byKey(const Key('cancel-edit')), findsNothing);
      await unmount(tester);
    });
  });

  testWidgets('Find a novel icon spins while a reply is being written', (
    tester,
  ) async {
    final search = NovelSearch(
      search: NarouSearchApi().search,
      store: _MemoryStore(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [novelSearchProvider.overrideWith((ref) => search)],
        child: MaterialApp(
          home: Scaffold(
            body: OutlinedButton.icon(
              onPressed: () {},
              icon: const FindNovelIcon(),
              label: const Text('Find a novel'),
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.travel_explore), findsOneWidget);
    expect(find.byKey(const Key('find-novel-busy')), findsNothing);

    search.busy = true;
    search.notifyListeners();
    await tester.pump();
    expect(find.byKey(const Key('find-novel-busy')), findsOneWidget);
    expect(find.byIcon(Icons.travel_explore), findsNothing);

    search.busy = false;
    search.notifyListeners();
    await tester.pump();
    expect(find.byIcon(Icons.travel_explore), findsOneWidget);
  });
}

class _MemoryStore implements NovelSearchStore {
  final searches = <String, Map<String, dynamic>>{};

  @override
  Future<List<SavedNovelSearch>> list() async {
    final found = [
      for (final e in searches.entries)
        SavedNovelSearch.fromData(e.key, e.value),
    ].nonNulls.toList();
    found.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return found;
  }

  @override
  Future<Map<String, dynamic>?> load(String id) async =>
      searches[id] == null ? null : jsonDecode(jsonEncode(searches[id]));

  @override
  Future<void> save(String id, Map<String, dynamic> data) async {
    searches[id] = jsonDecode(jsonEncode(data));
  }

  @override
  Future<void> delete(String id) async {
    searches.remove(id);
  }
}
