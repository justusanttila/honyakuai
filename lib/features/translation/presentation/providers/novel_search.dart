import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/utils/story_dates.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/background_work.dart';
import '../../../../services/work_notices.dart';
import '../../../../core/database/app_database.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../books/domain/book_details_service.dart';
import '../../../books/domain/shelves.dart';
import '../../../books/presentation/book_providers.dart';
import '../../../input/domain/syosetu/narou_search_api.dart';
import '../../../input/domain/syosetu/novel_episode_reader.dart';
import '../../../input/domain/syosetu/novel_search_agent.dart';
import '../../../input/domain/syosetu/novel_site_search.dart';
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../../../library_chat/domain/library_book.dart';
import '../../../library_chat/domain/library_chat_files.dart';
import '../../../library_chat/domain/library_proposal.dart';
import '../../../library_chat/domain/library_tools.dart';
import '../../../reader/presentation/reader_providers.dart';
import '../../domain/session/context_usage.dart';
import 'chapter_status_provider.dart';

/// The novel searches. The open one outlives the search screen, and each is
/// saved after every answer, so results and conversations are still there
/// after importing a novel, reading it, or restarting the app. Several
/// searches are kept side by side, one per kind of story. They belong to
/// the library they are about: another account's library has its own.
final novelSearchProvider = ChangeNotifierProvider<NovelSearch>((ref) {
  late final NovelSearch search;
  search = NovelSearch(
    search: ref.watch(novelSiteSearchProvider).search,
    store: ref.watch(novelSearchStoreProvider),
    readEpisode: NovelEpisodeReader().read,
    libraryTools: LibraryTools(
      ref.watch(databaseProvider),
      books: () => search.library,
      details: ref.watch(bookDetailsServiceProvider),
      lastRead: () => ref.read(lastReadProvider),
      estimateTokens: (bookId, chapters) async {
        final measure = await ref.read(batchMeasureProvider(bookId).future);
        return chapters.fold<int>(
          0,
          (sum, c) =>
              sum +
              measure.answerTokens(
                characters: c.untranslatedLength,
                paragraphs: c.untranslated,
              ),
        );
      },
    ),
  );
  ref.listen<bool>(
    novelSearchIncludeR18Provider,
    (_, include) => search.includeR18 = include,
    fireImmediately: true,
  );
  // The first list right away, later ones a moment after: the books can
  // change while the widgets showing them are being built, when nothing
  // may tell others to.
  var starting = true;
  ref.listen<List<LibraryBook>>(_libraryBooksProvider, (_, books) {
    if (starting) {
      search.library = books;
    } else {
      scheduleMicrotask(() => search.library = books);
    }
  }, fireImmediately: true);
  starting = false;
  // A merge brings the chats of the other library in.
  final storage = ref.watch(accountStorageProvider);
  if (storage != null) {
    storage.addListener(search.findMerged);
    ref.onDispose(() => storage.removeListener(search.findMerged));
  }
  return search;
});

/// [books] as the chat is told of them: where each is from, its shelves
/// and how far it is read.
List<LibraryBook> libraryBooksOf(
  Iterable<Book> books, {
  List<Project> projects = const [],
  List<Shelf> shelves = const [],
  Map<int, Set<int>> seriesByShelf = const {},
  Map<String, ({int stored, int translated, int read})> counts = const {},
  Map<String, DateTime> lastRead = const {},
}) {
  final inSeries = <int?, int>{};
  for (final book in books) {
    inSeries[book.projectId] = (inSeries[book.projectId] ?? 0) + 1;
  }
  return [
    for (final book in books)
      LibraryBook(
        id: book.id,
        title: book.title,
        englishTitle: book.shownTitle,
        code: _novelCode(book.sourceUrl),
        series: (inSeries[book.projectId] ?? 0) > 1
            ? projects.where((p) => p.id == book.projectId).firstOrNull?.name
            : null,
        shelves: [
          for (final shelf in shelves)
            if (seriesByShelf[shelf.id]?.contains(book.projectId) ?? false)
              shelf.name,
        ],
        reading: readingStateOf(
          book,
          stored: counts[book.id]?.stored ?? 0,
          read: lastRead.containsKey(book.id),
        ),
      ),
  ];
}

/// A web novel's page as the search names it: `narou:n1234ab`.
String? _novelCode(String? url) {
  final ref = url == null ? null : SyosetuNovelRef.fromUserInput(url);
  if (ref == null) return null;
  final site = ref.isKakuyomu
      ? NovelSite.kakuyomu
      : ref.isR18
      ? NovelSite.r18
      : NovelSite.narou;
  return '${site.name}:${ref.ncode.toLowerCase()}';
}

final _libraryBooksProvider = Provider<List<LibraryBook>>(
  (ref) => libraryBooksOf(
    ref.watch(allBooksProvider).value ?? const [],
    projects: ref.watch(projectsProvider).value ?? const [],
    shelves: ref.watch(shelvesProvider).value ?? const [],
    seriesByShelf: ref.watch(seriesByShelfProvider).value ?? const {},
    counts: ref.watch(chapterCountsProvider).value ?? const {},
    lastRead: ref.watch(lastReadProvider),
  ),
);

const _includeR18Key = 'novel_search_include_r18';

SharedPreferences? _prefs(Ref ref) {
  try {
    return ref.read(sharedPreferencesProvider);
  } catch (_) {
    return null; // Tests without saved settings.
  }
}

/// Whether this build came from Google Play, the App Store or the
/// Microsoft Store. Those stores don't let an app lead people to adult
/// content itself, so their builds search only the general sites, the
/// 18+ switch isn't offered, and a link to an 18+ site that the reader
/// brings is imported after they say they are 18 or older, as the site
/// would ask in a browser.
final storeBuildProvider = Provider<bool>(
  (ref) => switch (Distribution.current) {
    Distribution.googlePlay ||
    Distribution.appStore ||
    Distribution.macAppStore ||
    Distribution.microsoftStore => true,
    _ => false,
  },
);

/// Whether the reader said they are 18 or older in this run of the app, so
/// a store build asks only once before importing links to the 18+ sites.
final adultConfirmedProvider = StateProvider<bool>((ref) => false);

/// Whether importing [input] should first ask the reader's age: in a store
/// build, for a link to one of the 18+ sites that the reader hasn't
/// already confirmed their age for. A bare ncode isn't asked about, since
/// nothing shows which site it is on.
bool asksAgeBeforeImport({
  required bool storeBuild,
  required bool confirmed,
  required SyosetuNovelRef? novel,
}) => storeBuild && !confirmed && (novel?.isR18 ?? false);

/// Whether Find a novel also searches the 18+ sites (Nocturne, Moonlight,
/// Midnight). Set in Settings and used by every search; always off in a
/// store build.
final novelSearchIncludeR18Provider =
    NotifierProvider<NovelSearchIncludeR18, bool>(NovelSearchIncludeR18.new);

class NovelSearchIncludeR18 extends Notifier<bool> {
  @override
  bool build() {
    if (ref.watch(storeBuildProvider)) return false;
    return _prefs(ref)?.getBool(_includeR18Key) ?? false;
  }

  /// Changes the setting and saves it.
  void set(bool include) {
    if (include == state || ref.read(storeBuildProvider)) return;
    state = include;
    _prefs(ref)?.setBool(_includeR18Key, include);
  }
}

/// Where the open library's searches are saved, null while one library
/// closes and the next opens; tests replace it.
final novelSearchStoreProvider = Provider<NovelSearchStore?>((ref) {
  final storage = ref.watch(accountStorageProvider);
  if (storage == null) return FileNovelSearchStore(databaseFolder);
  final open = ref.watch(openLibraryProvider);
  if (open == null) return null;
  // The folder of this library, whichever is open when a save comes.
  final folder = storage.databases.folderOf(open);
  return FileNovelSearchStore(() async => folder);
});

/// A saved search as the list of searches shows it.
class SavedNovelSearch {
  const SavedNovelSearch({
    required this.id,
    required this.title,
    required this.updatedAt,
    this.requests = 0,
  });

  final String id;

  /// The name the model gave the search, or else its first request.
  final String title;
  final DateTime updatedAt;
  final int requests;

  static SavedNovelSearch? fromData(String id, Map<String, dynamic> data) {
    final rounds = data['rounds'];
    if (rounds is! List || rounds.isEmpty) return null;
    final first = rounds.first;
    return SavedNovelSearch(
      id: id,
      title: '${data['title'] ?? ''}'.trim().isNotEmpty
          ? '${data['title']}'.trim()
          : first is Map
          ? '${first['request'] ?? ''}'
          : '',
      updatedAt:
          DateTime.tryParse('${data['updatedAt'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      requests: rounds.length,
    );
  }
}

abstract class NovelSearchStore {
  /// Every saved search, most recently used first.
  Future<List<SavedNovelSearch>> list();

  Future<Map<String, dynamic>?> load(String id);

  Future<void> save(String id, Map<String, dynamic> data);

  Future<void> delete(String id);
}

/// Keeps each search in `library_chats/<id>.json` in the [library]'s folder.
class FileNovelSearchStore implements NovelSearchStore {
  FileNovelSearchStore(this.library);

  final Future<Directory> Function() library;

  Future<Directory> _dir() async =>
      Directory(p.join((await library()).path, libraryChatsFolder));

  Future<File> _file(String id) async =>
      File(p.join((await _dir()).path, '$id.json'));

  @override
  Future<List<SavedNovelSearch>> list() async {
    final dir = await _dir();
    final found = <SavedNovelSearch>[];
    if (!await dir.exists()) return found;
    await for (final entry in dir.list()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await entry.readAsString());
        if (decoded is! Map) continue;
        final saved = SavedNovelSearch.fromData(
          p.basenameWithoutExtension(entry.path),
          Map<String, dynamic>.from(decoded),
        );
        if (saved != null) found.add(saved);
      } catch (e) {
        AppLogger().w('Could not read a saved novel search', error: e);
      }
    }
    found.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return found;
  }

  @override
  Future<Map<String, dynamic>?> load(String id) async {
    final file = await _file(id);
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  /// Saves go one at a time: two at once would write the same file beside
  /// each other, and the newer one could be lost.
  Future<void> _saving = Future.value();

  @override
  Future<void> save(String id, Map<String, dynamic> data) {
    final saved = _saving.then((_) => _write(id, data));
    _saving = saved.then((_) {}, onError: (_) {});
    return saved;
  }

  Future<void> _write(String id, Map<String, dynamic> data) async {
    final file = await _file(id);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data));
    await temp.rename(file.path);
  }

  @override
  Future<void> delete(String id) async {
    final file = await _file(id);
    if (await file.exists()) await file.delete();
  }
}

/// A new id for a saved search; ids sort by when the search began.
String newNovelSearchId() =>
    'search-${DateTime.now().toUtc().microsecondsSinceEpoch}';

/// The API the search uses; tests replace it.
final narouSearchApiProvider = Provider<NarouSearchApi>(
  (ref) => NarouSearchApi(),
);

/// Every site the chat searches; tests replace it.
final novelSiteSearchProvider = Provider<NovelSiteSearch>(
  (ref) => NovelSiteSearch(narou: ref.watch(narouSearchApiProvider)),
);

/// One request the user made and what it found.
class NovelSearchRound {
  NovelSearchRound(this.request);

  /// What the user asked, as the screen shows it.
  final String request;

  /// What was sent to the model, when it says more than [request] (the
  /// attached novels, or the details of a "More like" request from an
  /// older build).
  String? sent;
  List<NovelPick>? picks;

  /// What the model said in words: an answer, a clarifying question, or a
  /// note with its results.
  String? answer;

  /// Quick replies offered with a clarifying question.
  List<String> options = const [];

  /// Titles of the novels the user attached to this message.
  List<String> attached = const [];

  /// Changes to the library the model proposed, each a card to approve.
  List<LibraryProposal> proposals = const [];

  /// Whether the request got an answer (results, words or a proposal).
  bool get answered => picks != null || answer != null || proposals.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'request': request,
    if (sent != null && sent != request) 'sent': sent,
    if (picks != null) 'picks': [for (final pick in picks!) pick.toJson()],
    if (answer != null) 'answer': answer,
    if (options.isNotEmpty) 'options': options,
    if (attached.isNotEmpty) 'attached': attached,
    if (proposals.isNotEmpty)
      'proposals': [for (final p in proposals) p.toJson()],
  };

  static NovelSearchRound fromJson(Map<String, dynamic> json) {
    final round = NovelSearchRound('${json['request'] ?? ''}');
    final sent = json['sent'];
    if (sent is String && sent.isNotEmpty) round.sent = sent;
    final picks = json['picks'];
    if (picks is List) {
      round.picks = [
        for (final p in picks)
          if (p is Map) NovelPick.fromJson(Map<String, dynamic>.from(p)),
      ].nonNulls.toList();
    }
    final answer = json['answer'];
    if (answer is String && answer.isNotEmpty) round.answer = answer;
    round.options = [
      for (final o in json['options'] as List? ?? const []) '$o',
    ];
    round.attached = [
      for (final a in json['attached'] as List? ?? const []) '$a',
    ];
    round.proposals = [
      for (final p in json['proposals'] as List? ?? const [])
        if (p is Map) ?LibraryProposal.fromJson(Map<String, dynamic>.from(p)),
    ];
    return round;
  }
}

/// A book from the library, told to the search so it can find stories
/// like it or answer questions about it.
class LibraryBookContext {
  const LibraryBookContext({
    required this.title,
    this.originalTitle,
    this.site,
    this.code,
    this.synopsis,
    this.tags = const [],
  });

  /// The title shown in the app (English when there is one).
  final String title;
  final String? originalTitle;

  /// Where the novel is published, such as Syosetu or Kakuyomu.
  final String? site;

  /// The novel's code on [site] (a Narou ncode or a Kakuyomu work id).
  final String? code;
  final String? synopsis;
  final List<String> tags;

  /// What the model is told about the book.
  String describe() {
    final parts = <String>[
      '"$title"',
      if (originalTitle != null && originalTitle != title)
        'original title 「$originalTitle」',
      if (site != null && code != null) 'on $site, code $code',
    ];
    final text = StringBuffer('A book from my library: ${parts.join(', ')}.');
    final about = synopsis?.trim() ?? '';
    if (about.isNotEmpty) {
      final short = about.length > 600 ? '${about.substring(0, 600)}…' : about;
      text.write(' Synopsis: $short');
    }
    if (tags.isNotEmpty) text.write(' Tags: ${tags.join(', ')}.');
    return text.toString();
  }
}

class NovelSearch extends ChangeNotifier {
  NovelSearch({
    required NovelSearchCall search,
    NovelSearchStore? store,
    NovelEpisodeRead? readEpisode,
    LibraryTools? libraryTools,
  }) : _store = store {
    _agent = NovelSearchAgent(
      runTurn:
          ({
            required messages,
            required tools,
            requiredTool,
            required maxTokens,
            cancelToken,
          }) {
            final ai = _ai;
            if (ai == null) throw StateError('No model chosen.');
            return ai.runToolTurn(
              messages: messages,
              tools: tools,
              requiredTool: requiredTool,
              maxTokens: maxTokens,
              cancelToken: cancelToken,
            );
          },
      search: search,
      readEpisode: readEpisode,
      libraryTools: libraryTools,
    );
    _restored = _restore();
  }

  final NovelSearchStore? _store;
  late final Future<void> _restored;
  late final NovelSearchAgent _agent;

  /// The open search's id; null until its first answer is saved.
  String? currentId;

  /// Every saved search, most recently used first.
  List<SavedNovelSearch> saved = const [];

  /// Links of the novels imported from the open search's results.
  final Set<String> imported = {};

  /// Opens the most recent search, as the app left it.
  Future<void> _restore() async {
    try {
      saved = await _store?.list() ?? const [];
      if (saved.isNotEmpty && rounds.isEmpty && !busy) {
        await _open(saved.first.id);
      }
      notifyListeners();
    } catch (e) {
      AppLogger().w('Could not read the saved novel searches', error: e);
    }
  }

  Future<void> _open(String id) async {
    final data = await _store?.load(id);
    _agent.reset();
    rounds.clear();
    imported.clear();
    attached.clear();
    error = null;
    currentId = data == null ? null : id;
    _outcomes.clear();
    if (data == null) return;
    _outcomes.addAll([
      for (final o in data['outcomes'] as List? ?? const []) '$o',
    ]);
    final agent = data['agent'];
    if (agent is Map) _agent.restore(Map<String, dynamic>.from(agent));
    rounds.addAll([
      for (final r in data['rounds'] as List? ?? const [])
        if (r is Map) NovelSearchRound.fromJson(Map<String, dynamic>.from(r)),
    ]);
    imported.addAll([
      for (final l in data['imported'] as List? ?? const []) '$l',
    ]);
  }

  /// Switches to a saved search.
  Future<void> open(String id) async {
    await _restored;
    if (busy) return;
    try {
      await _open(id);
    } catch (e) {
      error = 'Could not open that search: $e';
    }
    notifyListeners();
  }

  /// Leaves the open search (it stays saved) for an empty one. With
  /// [keepAttachments] the novels and books attached to the next message
  /// go along to the new one.
  void startNew({bool keepAttachments = false}) {
    if (busy) return;
    if (!keepAttachments) {
      attached.clear();
      attachedBooks.clear();
    }
    _agent.reset();
    rounds.clear();
    imported.clear();
    _outcomes.clear();
    error = null;
    currentId = null;
    notifyListeners();
  }

  /// Deletes a saved search; deleting the open one empties the screen.
  Future<void> delete(String id) async {
    if (busy && id == currentId) return;
    try {
      await _store?.delete(id);
    } catch (e) {
      AppLogger().w('Could not delete a saved novel search', error: e);
    }
    saved = [
      for (final s in saved)
        if (s.id != id) s,
    ];
    if (id == currentId) {
      startNew();
    } else {
      notifyListeners();
    }
  }

  Future<void> _save() async {
    if (rounds.isEmpty) return;
    final id = currentId ??= newNovelSearchId();
    final data = {
      'updatedAt': DateTime.now().toIso8601String(),
      if (_agent.title != null) 'title': _agent.title,
      'rounds': [for (final r in rounds) r.toJson()],
      'imported': imported.toList(),
      if (_outcomes.isNotEmpty) 'outcomes': _outcomes,
      'agent': _agent.toJson(),
    };
    final entry = SavedNovelSearch.fromData(id, data);
    if (entry != null) {
      saved = [
        entry,
        for (final s in saved)
          if (s.id != id) s,
      ];
      notifyListeners();
    }
    _saves++;
    try {
      await _store?.save(id, data);
    } catch (e) {
      AppLogger().w('Could not save the novel search', error: e);
    } finally {
      _saves--;
    }
  }

  /// Remembers that [pick] was imported, so its card says so.
  void markImported(NovelPick pick) {
    if (imported.add(pick.novel.link)) {
      notifyListeners();
      _save();
    }
  }

  bool isImported(NovelPick pick) => imported.contains(pick.novel.link);

  /// The books in the library, which the chat is told about.
  List<LibraryBook> get library => _agent.library;
  set library(List<LibraryBook> value) {
    _agent.library = value;
    notifyListeners();
  }

  /// Whether [pick] is a novel already in the library.
  bool isInLibrary(NovelPick pick) => _agent.inLibrary(pick.novel);

  /// What became of proposals since the last message, told to the model
  /// with the next one.
  final List<String> _outcomes = [];

  /// Notes that the reader decided on [proposal], or changed what is
  /// ticked in it, and saves it with the chat.
  void proposalChanged(LibraryProposal proposal, {bool decided = true}) {
    if (decided) {
      _outcomes.add(switch (proposal.state) {
        ProposalState.applied => 'I applied ${proposal.summary}.',
        ProposalState.dismissed => 'I turned down ${proposal.summary}.',
        ProposalState.undone => 'I took back ${proposal.summary}.',
        ProposalState.waiting => '',
      });
    }
    notifyListeners();
    _save();
  }

  /// Novels the user picked from the cards to talk about; they go with the
  /// next message.
  final List<NovelPick> attached = [];

  void attach(NovelPick pick) {
    if (attached.any((a) => a.novel.link == pick.novel.link)) return;
    attached.add(pick);
    notifyListeners();
  }

  void detach(NovelPick pick) {
    attached.removeWhere((a) => a.novel.link == pick.novel.link);
    notifyListeners();
  }

  /// Library books the user brought into the chat; they go with the next
  /// message.
  final List<LibraryBookContext> attachedBooks = [];

  void attachBook(LibraryBookContext book) {
    if (attachedBooks.any((b) => b.title == book.title)) return;
    attachedBooks.add(book);
    notifyListeners();
  }

  void detachBook(LibraryBookContext book) {
    attachedBooks.removeWhere((b) => b.title == book.title);
    notifyListeners();
  }

  /// A message that could not be answered, for the screen to put back in
  /// the text field.
  String? failedText;

  /// Sends a chat message, with the attached novels, in the open search.
  Future<void> send(String text, {required AIService? ai}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || busy) return;
    final picked = List.of(attached);
    final books = List.of(attachedBooks);
    final request = StringBuffer(trimmed);
    if (picked.isNotEmpty) {
      request.write('\n\n(Attached: ${picked.map(_describePick).join('; ')})');
    }
    for (final book in books) {
      request.write('\n\n(${book.describe()})');
    }
    attached.clear();
    attachedBooks.clear();
    final ok = await ask(
      request.toString(),
      ai: ai,
      refine: true,
      label: trimmed,
      attachedTitles: [
        for (final p in picked) p.englishTitle,
        for (final b in books) b.title,
      ],
    );
    if (!ok) {
      failedText = trimmed;
      attached
        ..clear()
        ..addAll(picked);
      attachedBooks
        ..clear()
        ..addAll(books);
      notifyListeners();
    }
  }

  /// An edit that could not be answered, for the screen to open again:
  /// the message's index and the edited text. The conversation is back as
  /// it was before the edit.
  ({int index, String text})? failedEdit;

  /// Whether the user's messages can be edited: not while a reply is
  /// coming, and only in searches whose requests are known.
  bool get canEdit =>
      !busy && rounds.isNotEmpty && _agent.requestCount == rounds.length;

  /// Replaces message [index] with [text] and asks again from there: the
  /// replies to it and every later message are dropped. The novels the
  /// message was about stay attached. When the new reply fails or is
  /// stopped, the conversation goes back to how it was.
  Future<void> edit(int index, String text, {required AIService? ai}) async {
    final trimmed = text.trim();
    await _restored;
    if (trimmed.isEmpty || !canEdit || index < 0 || index >= rounds.length) {
      return;
    }
    final old = rounds[index];
    final before = List.of(rounds);
    final agentBefore = _agent.toJson();
    final sent = old.sent;
    final String request;
    if (sent == null) {
      request = trimmed;
    } else if (sent.startsWith(old.request)) {
      // The attachments' descriptions follow the words.
      request = trimmed + sent.substring(old.request.length);
    } else {
      // A "More like" request from an older build: unchanged words ask the same again.
      request = trimmed == old.request ? sent : trimmed;
    }
    _agent.rewindTo(index);
    rounds.removeRange(index, rounds.length);
    final ok = await ask(
      request,
      ai: ai,
      refine: true,
      label: trimmed,
      attachedTitles: old.attached,
    );
    if (ok) return;
    _agent.restore(agentBefore);
    rounds
      ..clear()
      ..addAll(before);
    failedEdit = (index: index, text: trimmed);
    notifyListeners();
    await _save();
  }

  static String _describePick(NovelPick pick) =>
      '"${pick.englishTitle}" [${pick.novel.site.name}:${pick.novel.ncode}]';
  AIService? _ai;
  CancelToken? _cancel;

  /// Names this search's replies to [BackgroundWork].
  final Object _workKey = Object();

  /// The requests of the current search, oldest first.
  final List<NovelSearchRound> rounds = [];

  bool busy = false;
  String? activity;
  String? error;

  /// The open search's name, once the model has given one.
  String? get title => _agent.title;

  /// How full the open search's conversation is against [limit].
  ContextUsage? contextUsage(int limit) => _agent.contextUsage(limit);

  /// Follows the setting ([novelSearchIncludeR18Provider]).
  bool get includeR18 => _agent.includeR18;
  set includeR18(bool value) => _agent.includeR18 = value;

  /// The newest results.
  List<NovelPick>? get picks =>
      rounds.reversed.map((r) => r.picks).nonNulls.firstOrNull;

  bool get hasResults => picks != null;

  /// Starts a new search for [request] (the open one stays saved), or with
  /// [refine] continues the open one. Returns whether it got an answer.
  Future<bool> ask(
    String request, {
    required AIService? ai,
    bool refine = false,
    String? label,
    List<String> attachedTitles = const [],
  }) async {
    final text = request.trim();
    await _restored;
    if (text.isEmpty || busy) return false;
    if (ai == null) {
      error = 'Choose a model in Settings first.';
      notifyListeners();
      return false;
    }
    if (!ai.supportsToolCalls) {
      error =
          'The chosen model (${ai.provider.name}) cannot use tools, which '
          'the search needs. Pick another provider or model in Settings.';
      notifyListeners();
      return false;
    }
    _ai = ai;
    if (!refine) startNew();
    final told = _outcomes.length;
    final outcomes = _outcomes.where((o) => o.isNotEmpty).join(' ');
    final round = NovelSearchRound(label ?? text)
      ..attached = attachedTitles
      ..sent = text;
    rounds.add(round);
    var ok = false;
    busy = true;
    error = null;
    activity = 'Starting…';
    _cancel = CancelToken();
    notifyListeners();
    // Keeps the reply coming (and saved) with the phone locked or another
    // app in front, like translation runs and imports.
    BackgroundWork.instance.hold(_workKey, 'Answering in the library chat');
    try {
      final reply = await _agent.ask(
        outcomes.isEmpty ? text : '$text\n\n(Since then: $outcomes)',
        cancelToken: _cancel,
        onActivity: (message) {
          activity = message;
          notifyListeners();
        },
      );
      round
        ..picks = reply.picks
        ..answer = reply.answer
        ..options = reply.options
        ..proposals = reply.proposals;
      // What was decided while the reply came goes with the next message.
      _outcomes.removeRange(0, told);
      ok = true;
    } on DioException catch (e) {
      rounds.remove(round);
      if (e.type != DioExceptionType.cancel) error = '$e';
    } catch (e, st) {
      AppLogger().w('Novel search failed', error: e, stackTrace: st);
      rounds.remove(round);
      error = '$e';
    } finally {
      busy = false;
      activity = null;
      _cancel = null;
      notifyListeners();
    }
    await _save();
    BackgroundWork.instance.release(_workKey);
    if (ok || error != null) {
      final count = round.picks?.length;
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.novelSearch,
          title: ok ? 'The library chat replied' : 'The library chat failed',
          message: !ok
              ? error!
              : count != null
              ? '${formatCount(count)} ${count == 1 ? 'result' : 'results'} '
                    'for "${round.request}"'
              : 'Answer to "${round.request}"',
        ),
      );
    }
    return ok;
  }

  void stop() => _cancel?.cancel();

  /// The saves still being written.
  int _saves = 0;

  /// Stops the reply that is coming and waits until the chat is saved,
  /// before its library closes.
  Future<void> stopAndSave() async {
    stop();
    for (var i = 0; i < 100 && (busy || _saves > 0); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Lists the chats that came into the library with a merge.
  Future<void> findMerged() async {
    try {
      final found = await _store?.list() ?? const <SavedNovelSearch>[];
      final known = {for (final s in saved) s.id};
      final merged = found.where((s) => !known.contains(s.id)).toList();
      if (merged.isEmpty) return;
      saved = [...saved, ...merged]
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      notifyListeners();
    } catch (e) {
      AppLogger().w('Could not read the saved novel searches', error: e);
    }
  }

  bool _disposed = false;

  /// A reply can come in after the account was switched and this chat gone.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}

/// A short label for where a novel is published.
String novelSiteLabel(FoundNovel novel) {
  final genre = novel.genreName ?? '';
  final site = switch (novel.site) {
    NovelSite.r18 => genre.isEmpty ? '18+' : null,
    NovelSite.narou => 'Syosetu',
    NovelSite.kakuyomu => 'Kakuyomu',
    NovelSite.alphapolis => 'AlphaPolis',
  };
  return [?site, if (genre.isNotEmpty) genre].join(' · ');
}

/// When a novel started and when its latest chapter came out; null when
/// the search gave no dates (searches saved before dates were kept).
String? novelDatesLabel(FoundNovel novel) => storyDatesLabel(
  started: novel.firstPublished,
  latest: novel.lastUpdate,
  finished: novel.finished,
  shortStory: novel.shortStory,
);

/// 1234 as 1.2k, 56789 as 57k.
String formatCount(int n) => n >= 10000
    ? '${(n / 1000).round()}k'
    : n >= 1000
    ? '${(n / 1000).toStringAsFixed(1)}k'
    : '$n';
