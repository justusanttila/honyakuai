import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../input/domain/syosetu/narou_search_api.dart';
import '../../../input/domain/syosetu/novel_search_agent.dart';

/// The novel search of this session. It outlives the search screen, so the
/// last results are still there when the screen is opened again.
final novelSearchProvider = ChangeNotifierProvider<NovelSearch>(
  (ref) => NovelSearch(api: ref.watch(narouSearchApiProvider)),
);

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
}

class NovelSearch extends ChangeNotifier {
  NovelSearch({required NarouSearchApi api}) {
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
  }

  late final NovelSearchAgent _agent;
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
