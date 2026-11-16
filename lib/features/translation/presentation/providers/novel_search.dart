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
import '../../../input/domain/syosetu/novel_search_agent.dart';

/// The novel search. It outlives the search screen and is saved after each
/// answer, so the last results and the conversation are still there after
/// importing a novel, reading it, or restarting the app.
final novelSearchProvider = ChangeNotifierProvider<NovelSearch>(
  (ref) => NovelSearch(
    api: ref.watch(narouSearchApiProvider),
    store: ref.watch(novelSearchStoreProvider),
  ),
);

/// Where the search is saved; tests replace it.
final novelSearchStoreProvider = Provider<NovelSearchStore>(
  (ref) => FileNovelSearchStore(),
);

abstract class NovelSearchStore {
  Future<Map<String, dynamic>?> load();

  /// Saves [data], or forgets the saved search when it is null.
  Future<void> save(Map<String, dynamic>? data);
}

/// Keeps the search in Documents/HonyakuAI/novel_search.json.
class FileNovelSearchStore implements NovelSearchStore {
  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'HonyakuAI'));
    await dir.create(recursive: true);
    return File(p.join(dir.path, 'novel_search.json'));
  }

  @override
  Future<Map<String, dynamic>?> load() async {
    final file = await _file();
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  @override
  Future<void> save(Map<String, dynamic>? data) async {
    final file = await _file();
    if (data == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data));
    await temp.rename(file.path);
  }
}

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

  Map<String, dynamic> toJson() => {
    'request': request,
    if (picks != null) 'picks': [for (final pick in picks!) pick.toJson()],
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
    return round;
  }
}

class NovelSearch extends ChangeNotifier {
  NovelSearch({required NarouSearchApi api, NovelSearchStore? store})
    : _store = store {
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
    );
    _restored = _restore();
  }

  final NovelSearchStore? _store;
  late final Future<void> _restored;
  late final NovelSearchAgent _agent;

  /// Links of the novels imported from the results.
  final Set<String> imported = {};

  Future<void> _restore() async {
    try {
      final data = await _store?.load();
      if (data == null || rounds.isNotEmpty) return;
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
      notifyListeners();
    } catch (e) {
      AppLogger().w('Could not read the saved novel search', error: e);
    }
  }

  Future<void> _save() async {
    try {
      await _store?.save(
        rounds.isEmpty && imported.isEmpty && !includeR18
            ? null
            : {
                'includeR18': includeR18,
                'rounds': [for (final r in rounds) r.toJson()],
                'imported': imported.toList(),
                'agent': _agent.toJson(),
              },
      );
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

  /// Starts a new search for [request] (forgetting the last one), or with
  /// [refine] asks for changes to the last results.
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
    if (!refine) {
      _agent.reset();
      rounds.clear();
    }
    final round = NovelSearchRound(label ?? text);
    rounds.add(round);
    busy = true;
    error = null;
    activity = 'Starting…';
    _cancel = CancelToken();
    notifyListeners();
    try {
      round.picks = await _agent.ask(
        text,
        cancelToken: _cancel,
        onActivity: (message) {
          activity = message;
          notifyListeners();
        },
      );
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

  void stop() => _cancel?.cancel();

  void clear() {
    if (busy) return;
    _agent.reset();
    rounds.clear();
    error = null;
    notifyListeners();
    _save();
  }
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
