import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../input/domain/syosetu/narou_search_api.dart';
import '../../../input/domain/syosetu/novel_episode_reader.dart';
import '../../../input/domain/syosetu/novel_search_agent.dart';

/// The novel searches. The open one outlives the search screen, and each is
/// saved after every answer, so results and conversations are still there
/// after importing a novel, reading it, or restarting the app. Several
/// searches are kept side by side, one per kind of story.
final novelSearchProvider = ChangeNotifierProvider<NovelSearch>(
  (ref) => NovelSearch(
    api: ref.watch(narouSearchApiProvider),
    store: ref.watch(novelSearchStoreProvider),
    readEpisode: NovelEpisodeReader().read,
  ),
);

/// Where searches are saved; tests replace it.
final novelSearchStoreProvider = Provider<NovelSearchStore>(
  (ref) => FileNovelSearchStore(),
);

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

/// Keeps each search in Documents/HonyakuAI/novel_searches/`<id>.json`.
class FileNovelSearchStore implements NovelSearchStore {
  Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'HonyakuAI', 'novel_searches'));
    await dir.create(recursive: true);
    // The single search kept before searches were listed.
    final old = File(p.join(docs.path, 'HonyakuAI', 'novel_search.json'));
    if (await old.exists()) {
      await old.rename(p.join(dir.path, '${newNovelSearchId()}.json'));
    }
    return dir;
  }

  Future<File> _file(String id) async =>
      File(p.join((await _dir()).path, '$id.json'));

  @override
  Future<List<SavedNovelSearch>> list() async {
    final dir = await _dir();
    final found = <SavedNovelSearch>[];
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

  @override
  Future<void> save(String id, Map<String, dynamic> data) async {
    final file = await _file(id);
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

/// One request the user made and what it found.
class NovelSearchRound {
  NovelSearchRound(this.request);

  /// What the user asked, as the screen shows it.
  final String request;
  List<NovelPick>? picks;

  /// The model's answer in words, when the request was a question.
  String? answer;

  /// Whether the request got an answer (results or words).
  bool get answered => picks != null || answer != null;

  Map<String, dynamic> toJson() => {
    'request': request,
    if (picks != null) 'picks': [for (final pick in picks!) pick.toJson()],
    if (answer != null) 'answer': answer,
  };

  static NovelSearchRound fromJson(Map<String, dynamic> json) {
    final round = NovelSearchRound('${json['request'] ?? ''}');
    final picks = json['picks'];
    if (picks is List) {
      round.picks = [
        for (final p in picks)
          if (p is Map) NovelPick.fromJson(Map<String, dynamic>.from(p)),
      ].nonNulls.toList();
    }
    final answer = json['answer'];
    if (answer is String && answer.isNotEmpty) round.answer = answer;
    return round;
  }
}

class NovelSearch extends ChangeNotifier {
  NovelSearch({
    required NarouSearchApi api,
    NovelSearchStore? store,
    NovelEpisodeRead? readEpisode,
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
      search: api.search,
      readEpisode: readEpisode,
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
    error = null;
    currentId = data == null ? null : id;
    if (data == null) return;
    _agent.includeR18 = data['includeR18'] == true;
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

  /// Leaves the open search (it stays saved) for an empty one.
  void startNew() {
    if (busy) return;
    _agent.reset();
    rounds.clear();
    imported.clear();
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
      'includeR18': includeR18,
      'rounds': [for (final r in rounds) r.toJson()],
      'imported': imported.toList(),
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
    try {
      await _store?.save(id, data);
    } catch (e) {
      AppLogger().w('Could not save the novel search', error: e);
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
  AIService? _ai;
  CancelToken? _cancel;

  /// The requests of the current search, oldest first.
  final List<NovelSearchRound> rounds = [];

  bool busy = false;
  String? activity;
  String? error;

  /// The open search's name, once the model has given one.
  String? get title => _agent.title;

  bool get includeR18 => _agent.includeR18;
  set includeR18(bool value) {
    _agent.includeR18 = value;
    notifyListeners();
    _save();
  }

  /// The newest results.
  List<NovelPick>? get picks =>
      rounds.reversed.map((r) => r.picks).nonNulls.firstOrNull;

  bool get hasResults => picks != null;

  /// Starts a new search for [request] (the open one stays saved), or with
  /// [refine] asks for changes to the open search's results.
  Future<void> ask(
    String request, {
    required AIService? ai,
    bool refine = false,
    String? label,
  }) async {
    final text = request.trim();
    await _restored;
    if (text.isEmpty || busy) return;
    if (ai == null) {
      error = 'Choose a model in Settings first.';
      notifyListeners();
      return;
    }
    if (!ai.supportsToolCalls) {
      error =
          'The chosen model (${ai.provider.name}) cannot use tools, which '
          'the search needs. Pick another provider or model in Settings.';
      notifyListeners();
      return;
    }
    _ai = ai;
    if (!refine) startNew();
    final round = NovelSearchRound(label ?? text);
    rounds.add(round);
    busy = true;
    error = null;
    activity = 'Starting…';
    _cancel = CancelToken();
    notifyListeners();
    try {
      final reply = await _agent.ask(
        text,
        cancelToken: _cancel,
        onActivity: (message) {
          activity = message;
          notifyListeners();
        },
      );
      round
        ..picks = reply.picks
        ..answer = reply.answer;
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
  }

  /// Searches for novels like [pick] (keeping the conversation, so the
  /// model knows what the user asked for).
  Future<void> moreLike(NovelPick pick, {required AIService? ai}) => ask(
    'More like "${pick.englishTitle}" (${pick.novel.site.name}:${pick.novel.ncode}): '
    '${pick.summary} Tags: ${pick.tags.join(', ')}. Find other novels with a '
    'similar premise and feel, and leave this one out.',
    ai: ai,
    refine: true,
    label: 'More like "${pick.englishTitle}"',
  );

  /// Asks the model a question about [pick]; it may read the novel's
  /// synopsis and episodes to answer.
  Future<void> askAbout(
    NovelPick pick,
    String question, {
    required AIService? ai,
  }) => ask(
    'About "${pick.englishTitle}" (${pick.novel.site.name}:${pick.novel.ncode}): '
    '${question.trim()}',
    ai: ai,
    refine: true,
    label: 'About "${pick.englishTitle}": ${question.trim()}',
  );

  void stop() => _cancel?.cancel();
}

/// A short label for where a novel is published.
String novelSiteLabel(NarouNovel novel) => novel.site == NarouSite.r18
    ? (novel.genreName ?? '18+')
    : 'Syosetu${novel.genreName == null ? '' : ' · ${novel.genreName}'}';

/// 1234 as 1.2k, 56789 as 57k.
String formatCount(int n) => n >= 10000
    ? '${(n / 1000).round()}k'
    : n >= 1000
    ? '${(n / 1000).toStringAsFixed(1)}k'
    : '$n';
