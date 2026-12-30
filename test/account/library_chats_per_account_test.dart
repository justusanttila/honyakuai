import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/account/domain/account_storage.dart';
import 'package:honyakuai/features/library_chat/domain/library_proposal.dart';
import 'package:honyakuai/features/library_chat/presentation/library_proposals.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// The library chats belong to the library they are about: a card names its
/// series and shelves by numbers that mean others in another library.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late Directory dir;
  late Directory documents;
  AccountStorage? storage;
  ProviderContainer? container;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('honyaku_chats_');
    documents = await Directory(p.join(dir.path, 'documents')).create();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    // Deciding on a card saves the chat without waiting for it, and the
    // folder can't be deleted while that is being written.
    await container?.read(novelSearchProvider).stopAndSave();
    container?.dispose();
    container = null;
    storage?.dispose();
    storage = null;
    await AppDatabase.closeShared();
    currentDatabaseFolder = null;
    await dir.delete(recursive: true);
  });

  Future<AccountStorage> start([String? account]) async {
    final started = storage = await AccountStorage.start(
      preferences: await SharedPreferences.getInstance(),
      signedIn: () async => account == null ? null : (id: account, email: null),
      support: dir,
      documents: documents,
    );
    container = ProviderContainer(
      overrides: [accountStorageProvider.overrideWithValue(started)],
    );
    return started;
  }

  /// The open library's chat, once its saved ones are read and the latest
  /// is open.
  Future<NovelSearch> chat() async {
    final search = container!.read(novelSearchProvider);
    for (var i = 0; i < 50 && search.rounds.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return search;
  }

  Map<String, dynamic> chatWith(LibraryProposal card) => {
    'updatedAt': '2026-12-28T12:00:00',
    'rounds': [
      {
        'request': 'Sort my shelves',
        'proposals': [card.toJson()],
      },
    ],
  };

  ShelfProposal putOnShelf(int series, {ShelfUndo? undo}) => ShelfProposal(
    moves: [ShelfMove(projectId: series, title: 'Mine', shelf: 'Fantasy')],
    newShelves: ['Fantasy'],
    undo: undo,
  );

  test('each account sees only its own chats', () async {
    final storage = await start();
    await container!
        .read(novelSearchStoreProvider)!
        .save('search-1', chatWith(putOnShelf(1)));
    expect((await chat()).rounds.single.request, 'Sort my shelves');

    await storage.signedIn('a');
    expect((await chat()).saved, isEmpty);
    expect((await chat()).rounds, isEmpty);

    await storage.signedOut();
    expect((await chat()).saved.single.id, 'search-1');
  });

  test('a chat merged into an account keeps its cards on its own '
      'series', () async {
    final storage = await start();
    final db = AppDatabase();
    final mine = await db.projectsDao.createProject('Mine');
    await container!
        .read(novelSearchStoreProvider)!
        .save('search-1', chatWith(putOnShelf(mine)));

    await storage.signedIn('a');
    final dao = AppDatabase().projectsDao;
    // The account's series have the numbers the signed-out ones had.
    for (final name in ['First', 'Second', 'Third']) {
      await dao.createProject(name);
    }
    expect((await dao.getProject(mine))!.name, isNot('Mine'));
    final open = container!.read(novelSearchProvider);
    await storage.mergeUnsigned();
    final search = await chat();
    expect(search, same(open));
    await search.open('search-1');
    final card = search.rounds.single.proposals.single as ShelfProposal;
    await container!.read(libraryProposalsProvider).apply(card);

    expect(card.error, isNull);
    final merged = (await dao.getProjects()).singleWhere(
      (s) => s.name == 'Mine',
    );
    expect(await AppDatabase().shelvesDao.watchSeriesByShelf().first, {
      (await AppDatabase().shelvesDao.getShelves()).single.id: {merged.id},
    });

    await container!.read(libraryProposalsProvider).undo(card);
    expect(await AppDatabase().shelvesDao.getShelves(), isEmpty);
  });

  test('chats from before go to the library open at the start, with their '
      'shelf cards closed', () async {
    final shared = await Directory(
      p.join(documents.path, 'HonyakuAI', 'novel_searches'),
    ).create(recursive: true);
    final applied = putOnShelf(
      1,
      undo: const ShelfUndo(shelves: {1: []}, created: [1], renamed: {}),
    )..state = ProposalState.applied;
    for (final (id, card) in [('1', putOnShelf(1)), ('2', applied)]) {
      await File(
        p.join(shared.path, 'search-$id.json'),
      ).writeAsString(jsonEncode(chatWith(card)));
    }

    final storage = await start('a');

    final search = await chat();
    expect(search.saved.map((s) => s.id), {'search-1', 'search-2'});
    Future<ShelfProposal> card(String id) async {
      await search.open(id);
      return search.rounds.single.proposals.single as ShelfProposal;
    }

    expect((await card('search-1')).state, ProposalState.dismissed);
    expect((await card('search-2')).state, ProposalState.applied);
    expect((await card('search-2')).undo, isNull);
    expect(shared.existsSync(), isFalse);

    await storage.signedOut();
    expect((await chat()).saved, isEmpty);
  });
}
