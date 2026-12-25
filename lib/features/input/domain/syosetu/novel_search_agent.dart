import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/language/story_talk.dart';
import '../../../../services/app_logger.dart';
import '../../../library_chat/domain/library_book.dart';
import '../../../library_chat/domain/library_proposal.dart';
import '../../../library_chat/domain/library_tools.dart';
import '../../../translation/domain/session/context_pruning.dart';
import '../../../translation/domain/session/context_usage.dart';
import 'narou_search_api.dart';
import 'novel_site_search.dart';
import 'written_tool_call.dart';

/// One novel the model picked, with its translated description.
class NovelPick {
  const NovelPick({
    required this.novel,
    required this.englishTitle,
    required this.summary,
    required this.tags,
    required this.why,
  });

  final FoundNovel novel;
  final String englishTitle;

  /// A short English summary of the synopsis.
  final String summary;

  /// The novel's tags in English.
  final List<String> tags;

  /// Why it fits the request, and anything in it that may not.
  final String why;

  Map<String, dynamic> toJson() => {
    'novel': novel.toJson(),
    'englishTitle': englishTitle,
    'summary': summary,
    'tags': tags,
    'why': why,
  };

  static NovelPick? fromJson(Map<String, dynamic> json) {
    final raw = json['novel'];
    final novel = raw is Map
        ? FoundNovel.fromStored(Map<String, dynamic>.from(raw))
        : null;
    if (novel == null) return null;
    return NovelPick(
      novel: novel,
      englishTitle: '${json['englishTitle'] ?? novel.title}',
      summary: '${json['summary'] ?? ''}',
      tags: [for (final t in json['tags'] as List? ?? const []) '$t'],
      why: '${json['why'] ?? ''}',
    );
  }
}

/// What the agent gave back for one request: a ranked list, or an answer
/// in words to a question.
class NovelSearchReply {
  const NovelSearchReply({
    this.picks,
    this.answer,
    this.options = const [],
    this.proposals = const [],
  });

  final List<NovelPick>? picks;

  /// What the model said: an answer, a clarifying question, or a short
  /// note with the results.
  final String? answer;

  /// Quick replies the model offered with a clarifying question.
  final List<String> options;

  /// Changes to the library to approve.
  final List<LibraryProposal> proposals;

  NovelSearchReply withProposals(List<LibraryProposal> proposals) =>
      NovelSearchReply(
        picks: picks,
        answer: answer,
        options: options,
        proposals: proposals,
      );
}

/// Reads an episode of a novel; [NovelEpisodeReader.read] in the app.
typedef NovelEpisodeRead =
    Future<({String title, String text})?> Function(
      FoundNovel novel,
      int episode,
    );

/// What the agent is doing, for the screen.
typedef NovelSearchActivity = void Function(String message);

/// Runs one model turn; [AIService.runToolTurn] in the app.
typedef NovelSearchTurn =
    Future<mpa.ToolTurn> Function({
      required List<mpa.ChatMessage> messages,
      required List<mpa.ToolDefinition> tools,
      String? requiredTool,
      required int maxTokens,
      CancelToken? cancelToken,
    });

/// Runs a search on a novel site; [NovelSiteSearch.search] in the app.
typedef NovelSearchCall =
    Future<NarouSearchResult> Function(
      NarouSearchQuery query, {
      CancelToken? cancelToken,
    });

class NovelSearchException implements Exception {
  const NovelSearchException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The library's chat: finds novels to read and answers about the books the
/// reader has.
///
/// It turns an English description of the novel someone wants into searches
/// on the Japanese sites, runs them and returns the best matches, ranked and
/// translated. With [libraryTools] it also looks through the library and
/// proposes changes to it.
///
/// The conversation is kept, so a follow-up ("no harem", "more like the
/// second one") refines the last answer.
class NovelSearchAgent {
  NovelSearchAgent({
    required this.runTurn,
    required this.search,
    this.readEpisode,
    this.libraryTools,
    this.includeR18 = false,
    this.maxSearches = maxSearchesLimit,
  });

  final NovelSearchTurn runTurn;
  final NovelSearchCall search;

  /// Fetches episode text for [readTool]; without it only synopses can be
  /// read.
  final NovelEpisodeRead? readEpisode;

  /// What it can do with the reader's own books; without it the chat only
  /// knows of them.
  final LibraryTools? libraryTools;

  /// Whether the 18+ sites may be searched.
  bool includeR18;

  /// Searches allowed per request before the model must answer.
  final int maxSearches;

  static const searchTool = 'search_novels';
  static const submitTool = 'submit_results';
  static const readTool = 'read_novel';
  static const clarifyTool = 'ask_reader';

  /// Episodes the model may read per request.
  static const maxReads = 6;

  /// Episode text sent to the model is cut after this many characters.
  static const episodeChars = 8000;
  static const _maxTokens = 12000;

  /// Library tool calls allowed per request, against a model going round
  /// in circles.
  static const maxLibraryCalls = 25;

  /// Books told at the start of a chat; the model lists the rest itself.
  static const _maxBooksTold = 300;

  final List<mpa.ChatMessage> _messages = [];

  /// The books in the reader's library; the app keeps it current. Each
  /// request tells the model only what changed since the conversation last
  /// heard, so earlier messages stay cacheable.
  List<LibraryBook> library = const [];

  /// What the books are called in this conversation.
  final BookNames _names = BookNames();

  /// What this conversation was last told the library holds: a book's id to
  /// the line it was told.
  final Map<String, String> _libraryTold = {};

  /// Whether [novel] is in the reader's library. An ncode is the same on
  /// Syosetu and its 18+ sites.
  bool inLibrary(FoundNovel novel) => library.any(
    (book) => switch (book.code) {
      final code? => code.endsWith(':${novel.ncode}'),
      _ => false,
    },
  );

  /// Every novel a search returned, by site and ncode.
  final Map<String, FoundNovel> _seen = {};

  bool get hasConversation => _messages.isNotEmpty;

  /// Where each request's message sits in the conversation, oldest first.
  final List<int> _requestAt = [];

  /// What the conversation had been told about the library before each
  /// request, so [rewindTo] can tell the model again what it no longer
  /// heard.
  final List<Map<String, String>> _toldAt = [];

  /// How many requests the conversation holds.
  int get requestCount => _requestAt.length;

  /// Forgets request [request] and everything after it, so the request can
  /// be asked again in other words (the user edited their message). Returns
  /// false when there is no such request.
  bool rewindTo(int request) {
    if (request < 0 || request >= _requestAt.length) return false;
    if (request == 0) {
      // Nothing is left of the conversation; the next answer names it anew.
      _messages.clear();
      _libraryTold.clear();
      _requestAt.clear();
      _toldAt.clear();
      _names.clear();
      _meter.reset();
      title = null;
      return true;
    }
    _messages.removeRange(_requestAt[request], _messages.length);
    _libraryTold
      ..clear()
      ..addAll(_toldAt[request]);
    _requestAt.removeRange(request, _requestAt.length);
    _toldAt.removeRange(request, _toldAt.length);
    _meter.invalidate();
    return true;
  }

  final ChatContextMeter _meter = ChatContextMeter();

  /// How full the conversation is against [limit], for the context meter.
  /// Null before the first request.
  ContextUsage? contextUsage(int limit) => _messages.isEmpty
      ? null
      : ContextUsage(
          used: _meter.used(() => ContextPruner.estimate(_messages)),
          limit: limit,
          reported: _meter.reported,
          cacheRead: _meter.cacheRead,
          remembered: _messages.where((m) => m.role == 'user').length,
        );

  /// A short name for this search that the model gave with its results.
  String? title;

  void reset() {
    _messages.clear();
    _seen.clear();
    _libraryTold.clear();
    _requestAt.clear();
    _toldAt.clear();
    _names.clear();
    _meter.reset();
    title = null;
  }

  /// The conversation and every novel seen, for saving.
  Map<String, dynamic> toJson() => {
    'messages': [for (final m in _messages) m.toJson()],
    'seen': [for (final n in _seen.values) n.toJson()],
    if (title != null) 'title': title,
    'libraryTold': _libraryTold,
    'books': _names.toJson(),
    'requests': [
      for (var i = 0; i < _requestAt.length; i++)
        {'at': _requestAt[i], 'told': _toldAt[i]},
    ],
    'context': _meter.chatState(
      used: _meter.used(() => ContextPruner.estimate(_messages)),
      turns: _messages.where((m) => m.role == 'user').length,
    ),
  };

  /// Continues a conversation saved with [toJson].
  void restore(Map<String, dynamic> json) {
    reset();
    var first = true;
    final saved = json['title'];
    if (saved is String && saved.trim().isNotEmpty) title = saved.trim();
    for (final m in json['messages'] as List? ?? const []) {
      if (m is Map) {
        final message = mpa.ChatMessage.fromJson(Map<String, dynamic>.from(m));
        // Saved searches pick up the current instructions.
        _messages.add(
          first && message.role == 'system'
              ? mpa.ChatMessage(role: 'system', content: systemPrompt)
              : message,
        );
        first = false;
      }
    }
    for (final n in json['seen'] as List? ?? const []) {
      final novel = n is Map
          ? FoundNovel.fromStored(Map<String, dynamic>.from(n))
          : null;
      if (novel != null) _seen[_key(novel.site, novel.ncode)] = novel;
    }
    // Searches saved before the library was told hear all of it next time.
    final context = json['context'];
    if (context is Map) _meter.restore(Map<String, dynamic>.from(context));
    // Chats from before books had names here are told all of them again.
    final told = json['books'] is List ? json['libraryTold'] : null;
    _names.restore(json['books'] is List ? json['books'] : null);
    if (told is Map) {
      told.forEach((k, v) => _libraryTold['$k'] = '$v');
    }
    final requests = json['requests'];
    if (requests is List) {
      for (final r in requests) {
        if (r is! Map || r['at'] is! int) continue;
        final at = r['at'] as int;
        if (at <= 0 || at >= _messages.length) continue;
        _requestAt.add(at);
        final toldThen = r['told'];
        _toldAt.add({
          if (toldThen is Map)
            for (final e in toldThen.entries) '${e.key}': '${e.value}',
        });
      }
    } else {
      // Searches saved before requests were tracked: every user message
      // but the nudges is a request. What the library was then is not
      // known, so rewinding keeps what was told last.
      for (var i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.role == 'user' && !m.content.startsWith(_nudge)) {
          _requestAt.add(i);
          _toldAt.add(Map.of(_libraryTold));
        }
      }
    }
  }

  /// What the next message tells the model about the library: all of it
  /// the first time, then only books added, removed or changed since.
  String? _libraryNote() {
    final now = {for (final book in library) book.id: book.describe()};
    final first = _libraryTold.isEmpty;
    String line(MapEntry<String, String> e) => '${_names.of(e.key)} ${e.value}';
    final added = [
      for (final e in now.entries)
        if (!_libraryTold.containsKey(e.key)) line(e),
    ];
    final changed = [
      for (final e in now.entries)
        if (_libraryTold[e.key] case final told? when told != e.value) line(e),
    ];
    final removed = [
      for (final id in _libraryTold.keys)
        if (!now.containsKey(id)) _names.of(id),
    ];
    _libraryTold
      ..clear()
      ..addAll(now);
    if (first) {
      if (added.isEmpty) return null;
      final more = added.length - _maxBooksTold;
      return '(Books in my library:\n${added.take(_maxBooksTold).join('\n')}'
          '${more > 0 ? '\nand $more more' : ''})';
    }
    final note = [
      if (added.isNotEmpty) '(Now also in my library:\n${added.join('\n')})',
      if (changed.isNotEmpty) '(Changed in my library:\n${changed.join('\n')})',
      if (removed.isNotEmpty)
        '(No longer in my library: ${removed.join(', ')})',
    ].join('\n\n');
    return note.isEmpty ? null : note;
  }

  /// Drops the results of finished requests, so a long refining session
  /// doesn't fill the context. The reader only saw the novels the model
  /// submitted, and those stay in full in its submit calls. The app keeps
  /// every novel in [_seen], and a later search marks the ones that come
  /// up again ([_describe]), so the model needn't carry the old lists.
  /// Results shortened by older builds (one line per novel) go too.
  void _compactOldResults() {
    final before = ContextPruner.estimate(_messages);
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.role != 'tool' || m.content == _droppedNote) continue;
      if (!_resultLine.hasMatch(m.content)) continue;
      _messages[i] = mpa.ChatMessage.toolResult(
        toolCallId: m.toolCallId ?? '',
        content: _droppedNote,
        isError: m.toolResultIsError,
      );
      changed = true;
    }
    if (changed) _meter.shrink(before - ContextPruner.estimate(_messages));
  }

  static final _resultLine = RegExp(
    r'^(?:\[(?:narou|r18|kakuyomu|alphapolis):[a-z0-9/]+\] |b\d+[ :])',
    multiLine: true,
  );

  /// Novels earlier requests' searches showed, and those the model
  /// submitted for them, as they stood when the current request began.
  final Set<String> _shownBefore = {};
  final Set<String> _pickedBefore = {};

  void _noteEarlierNovels() {
    _shownBefore
      ..clear()
      ..addAll(_seen.keys);
    _pickedBefore.clear();
    for (final m in _messages) {
      for (final call in m.toolCalls) {
        final results = call.name == submitTool
            ? call.arguments['results']
            : null;
        if (results is! List) continue;
        for (final item in results) {
          if (item is! Map) continue;
          final ncode = '${item['ncode'] ?? ''}'.trim();
          if (ncode.isEmpty) continue;
          final site = NovelSite.parse(item['site']) ?? NovelSite.narou;
          _pickedBefore.add(_key(site, ncode));
        }
      }
    }
  }

  /// How the reminder to search or answer begins.
  static const _nudge = 'Use $searchTool to search';

  static const _droppedNote =
      '(Results of an earlier request, dropped. Novels from them that a '
      'new search shows again are marked.)';

  static String _key(NovelSite site, String ncode) =>
      '${site.name}:${ncode.toLowerCase()}';

  /// Answers [request]: a new search when nothing was asked before, a
  /// refinement of the last answer, or an answer to a question.
  Future<NovelSearchReply> ask(
    String request, {
    NovelSearchActivity? onActivity,
    CancelToken? cancelToken,
  }) async {
    if (_messages.isEmpty) {
      _messages.add(mpa.ChatMessage(role: 'system', content: systemPrompt));
    } else {
      _compactOldResults();
    }
    _noteEarlierNovels();
    final toldBefore = Map.of(_libraryTold);
    final libraryNote = _libraryNote();
    _requestAt.add(_messages.length);
    _toldAt.add(toldBefore);
    _messages.add(
      mpa.ChatMessage(
        role: 'user',
        content:
            '$request\n\n(18+ sites ${includeR18 ? 'may' : 'must not'} be '
            'searched for this request.)'
            '${libraryNote == null ? '' : '\n\n$libraryNote'}',
      ),
    );
    final start = _messages.length;
    try {
      final reply = await _loop(onActivity, cancelToken);
      // Shorten this request's results now rather than at the next send,
      // so the meter shows the room the next request really has.
      _compactOldResults();
      return reply;
    } catch (_) {
      // A broken exchange would make the next request fail too.
      _messages.removeRange(start - 1, _messages.length);
      _requestAt.removeLast();
      _toldAt.removeLast();
      _meter.invalidate();
      _libraryTold
        ..clear()
        ..addAll(toldBefore);
      rethrow;
    }
  }

  Future<NovelSearchReply> _loop(
    NovelSearchActivity? onActivity,
    CancelToken? cancelToken,
  ) async {
    var searches = 0;
    var reads = 0;
    var nudges = 0;
    var libraryCalls = 0;
    final proposals = <LibraryProposal>[];
    while (true) {
      final mustSubmit = searches >= maxSearches;
      onActivity?.call(
        searches > 0
            ? 'Reading the results…'
            : libraryCalls > 0
            ? 'Reading your library…'
            : 'Thinking…',
      );
      final turn = await runTurn(
        messages: _messages,
        tools: mustSubmit
            ? [submitDefinition]
            : [
                searchDefinition,
                readDefinition,
                clarifyDefinition,
                submitDefinition,
                if (libraryTools != null) ...LibraryTools.definitions,
              ],
        requiredTool: mustSubmit ? submitTool : null,
        maxTokens: _maxTokens,
        cancelToken: cancelToken,
      );
      _meter.record(
        turnContextTokens(turn),
        cacheRead: turn.cacheReadInputTokens,
      );
      _messages.add(
        mpa.ChatMessage(
          role: 'assistant',
          content: turn.text,
          toolCalls: turn.toolCalls,
          thinkingBlocks: turn.thinkingBlocks,
        ),
      );

      if (turn.toolCalls.isEmpty) {
        // Some models write the submit call into the reply as text
        // (`<submit_results>{...}</submit_results>` or bare JSON) instead
        // of calling the tool. Read it as the call it was meant to be.
        final written = WrittenToolCall.find(
          turn.text,
          submitTool,
          looksLikeArguments: (o) => o['results'] is List,
        );
        if (written != null) {
          final args = written.arguments;
          final (found, problem) = args == null
              ? (const <NovelPick>[], 'The results could not be read.')
              : _readPicks(args);
          if (found.isNotEmpty) {
            // The text stays in the history, so a follow-up still knows
            // what was shown.
            _takeTitle(args!);
            final message = '${args['message'] ?? ''}'.trim();
            return NovelSearchReply(
              picks: found,
              answer: message.isNotEmpty
                  ? message
                  : (written.rest.isEmpty ? null : written.rest),
              proposals: proposals,
            );
          }
          if (nudges++ < 1) {
            _messages.add(
              mpa.ChatMessage(
                role: 'user',
                content:
                    'You wrote $submitTool into your reply as text, so the '
                    'reader saw raw JSON and no result cards. $problem '
                    'Call the $submitTool tool itself instead of writing it.',
              ),
            );
            continue;
          }
          if (written.rest.isNotEmpty) {
            return NovelSearchReply(answer: written.rest, proposals: proposals);
          }
          throw NovelSearchException(
            'The model wrote its results as text that could not be read',
          );
        }
        // An answer in words, to a question about the results.
        if (turn.text.trim().isNotEmpty) {
          return NovelSearchReply(
            answer: turn.text.trim(),
            proposals: proposals,
          );
        }
        // The cards say it all.
        if (proposals.isNotEmpty) return NovelSearchReply(proposals: proposals);
        if (nudges++ >= 1) {
          throw NovelSearchException(
            'The model answered without searching or giving results'
            '${turn.text.trim().isEmpty ? '' : ': ${_preview(turn.text)}'}',
          );
        }
        _messages.add(
          mpa.ChatMessage(
            role: 'user',
            content:
                '$_nudge, then give your answer with '
                '$submitTool, or answer the question in words.',
          ),
        );
        continue;
      }

      List<NovelPick>? picks;
      String? note;
      NovelSearchReply? question;
      for (final call in turn.toolCalls) {
        switch (call.name) {
          case clarifyTool:
            final text = '${call.arguments['question'] ?? ''}'.trim();
            final options = call.arguments['options'];
            question = NovelSearchReply(
              answer: text.isEmpty ? turn.text.trim() : text,
              options: options is List
                  ? [
                      for (final o in options) '$o'.trim(),
                    ].where((o) => o.isNotEmpty).take(6).toList()
                  : const [],
            );
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content: 'Asked. The reader answers in the next message.',
              ),
            );
          case searchTool when searches < maxSearches:
            searches++;
            onActivity?.call(
              'Search $searches of up to $maxSearches: '
              '${_describeSearch(call.arguments)}',
            );
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content: await _runSearch(call.arguments, cancelToken),
              ),
            );
          case searchTool:
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content:
                    'No more searches for this request. Call $submitTool '
                    'with the best novels found so far.',
                isError: true,
              ),
            );
          case readTool when reads < maxReads:
            reads++;
            onActivity?.call(_describeRead(call.arguments));
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content: await _read(call.arguments),
              ),
            );
          case readTool:
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content:
                    'No more reading for this request. Answer with what '
                    'you have.',
                isError: true,
              ),
            );
          case submitTool:
            final (found, problem) = _readPicks(call.arguments);
            if (problem != null && found.isEmpty) {
              _messages.add(
                mpa.ChatMessage.toolResult(
                  toolCallId: call.id,
                  content: problem,
                  isError: true,
                ),
              );
            } else {
              picks = found;
              final message = '${call.arguments['message'] ?? ''}'.trim();
              if (message.isNotEmpty) note = message;
              _takeTitle(call.arguments);
              _messages.add(
                mpa.ChatMessage.toolResult(
                  toolCallId: call.id,
                  content: 'Shown to the user.',
                ),
              );
            }
          case final tool when libraryTools != null && LibraryTools.has(tool):
            onActivity?.call(LibraryTools.activity(tool));
            final answer = libraryCalls++ < maxLibraryCalls
                ? await libraryTools!.run(
                    tool,
                    call.arguments,
                    names: _names,
                    found: _novelFor,
                  )
                : const LibraryToolAnswer.error(
                    'No more library calls for this request. Answer now.',
                  );
            if (answer.proposal case final proposal?) proposals.add(proposal);
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content: answer.text,
                isError: answer.isError,
              ),
            );
          default:
            _messages.add(
              mpa.ChatMessage.toolResult(
                toolCallId: call.id,
                content: 'Unknown tool.',
                isError: true,
              ),
            );
        }
      }
      if (picks != null) {
        return NovelSearchReply(
          picks: picks,
          answer: note,
          proposals: proposals,
        );
      }
      if (question != null && (question.answer ?? '').isNotEmpty) {
        return question.withProposals(proposals);
      }
    }
  }

  /// The novel a tool call names by site and code, among those the
  /// searches returned. Without a site, or with the wrong one, the code
  /// alone decides.
  FoundNovel? _novelFor(Map<String, dynamic> args) {
    final code = '${args['ncode'] ?? ''}'.trim().toLowerCase();
    if (code.isEmpty) return null;
    final site = NovelSite.parse(args['site']);
    return (site == null ? null : _seen[_key(site, code)]) ??
        [
          for (final other in NovelSite.values) ?_seen[_key(other, code)],
        ].firstOrNull;
  }

  String _describeRead(Map<String, dynamic> args) {
    final novel = _novelFor(args);
    final name = novel == null ? 'a novel' : '「${novel.title}」';
    return _readsChapter(args)
        ? 'Reading chapter ${_chapterArg(args) ?? 1} of $name…'
        : 'Reading about $name…';
  }

  /// Whether a read_novel call asks for chapter text. Calls saved before
  /// the tool said "chapter" used "episode".
  static bool _readsChapter(Map<String, dynamic> args) =>
      args['part'] == 'chapter' || args['part'] == 'episode';

  static Object? _chapterArg(Map<String, dynamic> args) =>
      args['chapter'] ?? args['episode'];

  /// The full details of a novel from the searches, or the text of one of
  /// its episodes.
  Future<String> _read(Map<String, dynamic> args) async {
    final novel = _novelFor(args);
    if (novel == null) {
      return 'That ncode is not in any search result. Search for the novel '
          'first.';
    }
    if (!_readsChapter(args)) {
      return [
        _describe(novel, storyChars: 100000),
        if (novel.lastUpdate != null)
          'Last updated: ${novel.lastUpdate!.toIso8601String().substring(0, 10)}',
        'Reviews: ${novel.reviews}',
      ].join('\n');
    }
    final read = readEpisode;
    if (read == null || novel.site == NovelSite.alphapolis) {
      return 'Chapters cannot be read here.';
    }
    final arg = _chapterArg(args);
    final number = arg is num ? arg.toInt() : int.tryParse('${arg ?? ''}') ?? 1;
    if (!novel.shortStory && (number < 1 || number > novel.episodes)) {
      return 'The novel has chapters 1 to ${novel.episodes}.';
    }
    try {
      final episode = await read(novel, number);
      if (episode == null) {
        return 'Chapter $number could not be read (deleted or not public).';
      }
      final cut = episode.text.length > episodeChars;
      return [
        '[${novel.site.name}:${novel.ncode}] ${novel.title}, chapter $number: '
            '${episode.title}',
        cut ? episode.text.substring(0, episodeChars) : episode.text,
        if (cut)
          '(Cut here: the chapter is ${episode.text.length} characters long.)',
      ].join('\n\n');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      return 'Reading failed (${e.message ?? e.type.name}).';
    } catch (e) {
      return 'Reading failed ($e).';
    }
  }

  Future<String> _runSearch(
    Map<String, dynamic> args,
    CancelToken? cancelToken,
  ) async {
    final query = queryFrom(args, includeR18: includeR18);
    if (query == null) {
      return 'The 18+ sites are off for this request; search site "narou".';
    }
    if (query.site == NovelSite.alphapolis && query.words.isEmpty) {
      return 'AlphaPolis needs words to search for.';
    }
    try {
      final result = await search(query, cancelToken: cancelToken);
      for (final novel in result.novels) {
        _seen[_key(novel.site, novel.ncode)] = novel;
      }
      final shown = result.novels.take(15).toList();
      if (shown.isEmpty) {
        return 'No novels found (${result.total} matched before the '
            'filters this app applies itself). Try fewer or broader words.';
      }
      return [
        '${result.total} novels match these filters'
            '${query.minEpisodes != null || query.maxEpisodes != null ? ' before the chapter range' : ''}; '
            'the top ${shown.length} by this order:',
        for (final novel in shown) _describe(novel),
      ].join('\n\n');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      AppLogger().w('Novel search on ${query.site.name} failed', error: e);
      return 'The search failed (${e.message ?? e.type.name}). Try again '
          'or with other filters.';
    } on FormatException catch (e) {
      return 'The site answered oddly: ${e.message} Search another site.';
    }
  }

  /// The query a search call describes; null when it asks for an 18+ site
  /// while those are off.
  static NarouSearchQuery? queryFrom(
    Map<String, dynamic> args, {
    required bool includeR18,
  }) {
    final site = NovelSite.parse(args['site']) ?? NovelSite.narou;
    if (site == NovelSite.r18 && !includeR18) return null;
    List<String> words(Object? v) => v is List
        ? [for (final w in v) '$w'.trim()].where((w) => w.isNotEmpty).toList()
        : v is String && v.trim().isNotEmpty
        ? v.trim().split(RegExp(r'\s+'))
        : const [];
    List<int> numbers(Object? v) => v is List
        ? v
              .map((n) => n is num ? n.toInt() : int.tryParse('$n'))
              .whereType<int>()
              .toList()
        : const [];
    int? number(Object? v) => v is num
        ? v.toInt()
        : v == null
        ? null
        : int.tryParse('$v');
    bool? flag(Object? v) => switch (v) {
      'only' || true => true,
      'exclude' || false => false,
      _ => null,
    };
    final status = '${args['status'] ?? 'any'}';
    final order = '${args['order'] ?? 'best_rated'}';
    return NarouSearchQuery(
      site: site,
      words: words(args['words']),
      excludeWords: words(args['exclude_words']),
      tagsOnly: args['tags_only'] == true,
      genres: numbers(args['genres']).where(narouGenres.containsKey).toList(),
      r18Sites: numbers(
        args['r18_sites'],
      ).where(narouR18Sites.containsKey).toList(),
      status: narouStatuses.containsKey(status) ? status : 'any',
      order: narouOrders.containsKey(order) ? order : 'best_rated',
      minEpisodes: number(args['min_chapters'] ?? args['min_episodes']),
      maxEpisodes: number(args['max_chapters'] ?? args['max_episodes']),
      reincarnation: flag(args['reincarnation']),
      transported: flag(args['transported']),
      excludePaused: args['exclude_paused'] == true,
      kakuyomuGenres: [
        for (final g in words(args['kakuyomu_genres']))
          if (kakuyomuGenres.containsKey(g)) g,
      ],
      page: (number(args['page']) ?? 1).clamp(1, 20),
    );
  }

  /// Names the search after a submit call's `search_title`, when it has one.
  void _takeTitle(Map<String, dynamic> args) {
    final title = '${args['search_title'] ?? ''}'.trim();
    if (title.isEmpty) return;
    this.title = title.length > 60 ? '${title.substring(0, 60)}…' : title;
  }

  /// The picks a submit call names, and what was wrong with it.
  (List<NovelPick>, String?) _readPicks(Map<String, dynamic> args) {
    final raw = args['results'];
    if (raw is! List) {
      return (const <NovelPick>[], 'results must be a list.');
    }
    final picks = <NovelPick>[];
    final unknown = <String>[];
    final seenKeys = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final ncode = '${item['ncode'] ?? ''}'.trim().toLowerCase();
      final novel = _novelFor(Map<String, dynamic>.from(item));
      if (novel == null) {
        unknown.add(ncode);
        continue;
      }
      if (!seenKeys.add(_key(novel.site, novel.ncode))) continue;
      final tags = item['tags'];
      picks.add(
        NovelPick(
          novel: novel,
          englishTitle: '${item['english_title'] ?? ''}'.trim().isEmpty
              ? novel.title
              : '${item['english_title']}'.trim(),
          summary: '${item['summary'] ?? ''}'.trim(),
          tags: tags is List
              ? [
                  for (final t in tags) '$t'.trim(),
                ].where((t) => t.isNotEmpty).toList()
              : const [],
          why: '${item['why'] ?? ''}'.trim(),
        ),
      );
    }
    if (unknown.isEmpty) return (picks, null);
    return (
      picks,
      'These ncodes were not in any search result: ${unknown.join(', ')}. '
          'Only submit novels your searches returned.',
    );
  }

  /// A novel as search results show it, marked when it's in the library
  /// or came up for an earlier request. The marks sit on the first line.
  String _describe(FoundNovel novel, {int storyChars = 260}) {
    final text = novel.describe(storyChars: storyChars);
    final key = _key(novel.site, novel.ncode);
    final mark = inLibrary(novel)
        ? libraryMark
        : _pickedBefore.contains(key)
        ? pickedMark
        : _shownBefore.contains(key)
        ? shownMark
        : null;
    if (mark == null) return text;
    final end = text.indexOf('\n');
    return end < 0
        ? '$text $mark'
        : '${text.substring(0, end)} $mark${text.substring(end)}';
  }

  static const libraryMark = '(already in my library)';
  static const pickedMark = '(you recommended this earlier)';
  static const shownMark = '(shown in an earlier search)';

  static String _describeSearch(Map<String, dynamic> args) {
    final words = args['words'];
    final shown = words is List && words.isNotEmpty
        ? words.join(' ')
        : words is String && words.isNotEmpty
        ? words
        : null;
    final site = switch (NovelSite.parse(args['site'])) {
      NovelSite.r18 => '18+ sites',
      NovelSite.kakuyomu => 'Kakuyomu',
      NovelSite.alphapolis => 'AlphaPolis',
      _ => 'Syosetu',
    };
    return shown == null ? '$site…' : '$site, 「$shown」…';
  }

  static String _preview(String text) {
    final t = text.trim();
    return t.length > 200 ? '${t.substring(0, 200)}…' : t;
  }

  static const maxSearchesLimit = 15;

  static const systemPrompt =
      '''
You are the library chat of an app that translates novels. You help an English-speaking reader find Japanese web novels to translate and read, and look after the books they have.

Novels come from these sites (site in the tools):
- narou: Shousetsuka ni Narou (Syosetu), the largest. Search it first; its filters are the best.
- kakuyomu: Kakuyomu, with more modern fantasy, romantic comedy and literary work. Search it too when the reader names it, when Syosetu gives little, or for a broad request where it may add something.
- alphapolis: AlphaPolis, strong in romance, BL and light fantasy. The app can't import from it, so the reader can only look at a novel there. Search it when the reader asks for it or for what else is out there, and say in "why" that it can't be imported. It searches by words only.
- r18: Syosetu's 18+ sites (Nocturne, Moonlight, Midnight), only when the reader allows them.
Kakuyomu and AlphaPolis are read one page of about 20 novels at a time and slowly, so use few searches there; page gives the next page.

When the reader describes what they want to read, they do it in English. Turn that into searches with search_novels:
- Search in Japanese. Use the words Japanese authors put in titles, synopses and tags (for example スローライフ, 農業, 追放, ざまぁ, 悪役令嬢, 婚約破棄, 内政, 成り上がり, 主人公最強, 勘違い, ハーレム, 女主人公, 男主人公, 冒険者, ダンジョン, 料理, 職人, 現代ファンタジー). Several words must all match, so keep each search to one to three words and run a few different searches to cover synonyms.
- Use genres, status, the chapter range and the reincarnation/transported filters when the request implies them. Put what the reader does not want in exclude_words (e.g. ハーレム for "no harem"), but remember that many novels don't tag everything, so also check synopses and tags yourself.
- Results show when each story started and when its latest chapter came out; use them when the reader cares (for example "still updating", "recent", "an older classic"), and mention them in "why" when it matters (e.g. "ongoing but no new chapter since 2021").
- Order by best_rated or most_bookmarked unless the reader asks for something else (new, trending this week, long, etc.).
- Search as much as the request needs: easy requests take two or three searches, hard ones (rare themes, words authors may phrase differently) can take ten or more. When results are thin or off, try synonyms, related tags, a single broader word, other genres or another order before giving up. You have at most $maxSearchesLimit searches per request; then answer with submit_results.

Then pick the novels that fit best, best first: usually 5 to 10, fewer if few fit. For each give the site and ncode (the code after the site in the brackets) exactly as the search results show them, the title in natural English, a two or three sentence English summary of the synopsis (don't copy publisher blurbs or links), the important tags in English, and in "why" one or two sentences on why it fits, plus anything that may not fit (e.g. "tagged harem"). Leave out novels that clearly break the reader's wishes. Prefer finished, well rated novels when the reader doesn't say. Give the list by calling the submit_results tool; never write submit_results, its tags or its JSON into your reply, because the reader only sees result cards from a real tool call.

Also give the search a short name in search_title (2 to 6 words, like a shelf label: "Slow-life farming isekai", "Villainess romance, no harem"), so the reader can find it among their saved searches. Keep the same name on follow-ups unless the search has clearly changed direction.

The reader's messages may list the books in their library, and later say which were added, removed or changed. Each has a name for this chat (b1, b2…), where a web novel is from, its original title and the title the reader sees, the shelves it is on, and whether it is being read, caught up with or finished. Search results mark those novels "$libraryMark". The reader already has them, so leave them out of results. If one would have been a top pick, you may mention it in the message instead (e.g. "X, which you already have, also fits"). They are not a guide to the reader's taste unless the reader says so, or asks for more like a shelf or a book of theirs. When the reader asks about a novel in their library, or asks for it by name, talk about it or show it as usual. Call books by their titles when you write to the reader, never by b1.

When the reader follows up, refine the last answer: search again if needed and submit a new full list. Results of earlier requests are later dropped; the novels you submitted stay in your earlier answers. When a new search shows a novel again, it is marked "$pickedMark" or "$shownMark". One shown before but not picked was not rejected for good: if it fits the request as it stands now, pick it.

This is a chat. The reader sees your results as numbered cards (1, 2, 3 in the order you submitted them); "number 2" or "#2" means that novel in your latest list unless they say otherwise. A message may end with "(Attached: ...)" naming novels the reader picked from the cards; that is what "this one" or "these" refers to. "More like this" asks for other novels with a similar premise and feel; leave the attached ones out. Answers in words may use short Markdown (bold, lists).

Ask a clarifying question with ask_reader only when the request is too vague to search well (for example "something good" or "recommend me a novel"), never when it already says what kind of story it is. Ask one short question with two to five short quick-reply options (e.g. "Fantasy", "Romance", "Finished only"), and don't search in the same turn. If the reader's request is clear enough, search right away; you can mention assumptions in the message of submit_results.

When the reader asks a question instead (about one novel or about the results: its premise, tone, whether it gets dark, the romance, how two compare, whether it's worth reading), answer in plain words, without calling submit_results. Base the answer on what you can check: use read_novel for a novel's full synopsis and tags, and to read its first chapter (or a later one) when the question is about the writing, tone or content. Say what you read and don't present guesses as facts. Keep answers short and concrete; spoilers only if asked. $readerOutsideStoryRule

The library tools are there when the reader asks about their books or wants them changed; don't use them for a search for new novels unless it depends on what they have. ${LibraryTools.listTool} says how much of each book is loaded, translated and read, and when it was last read, so it answers questions such as "what did I leave half read?". ${LibraryTools.booksTool} gives tags and synopses. ${LibraryTools.checkTool} asks the sites for new chapters.

The propose_ tools change nothing by themselves: the reader gets a card with your proposal and applies it, unticks parts of it, or says what to change. After an answer such as "make the horror one smaller", propose the whole thing again as it should be now. Don't propose what wasn't asked for; you can suggest it in words. You can't delete books or shelves, take a title away, or merge series; say so if asked, and that the reader can do it in the library.

Sorting books onto shelves: a shelf holds whole series, and naming one book of a series moves the series. Read what the books are first, with ${LibraryTools.booksTool} for as many as you have to sort. Use the shelves there are where they fit, keep new ones few (usually 3 to 8, each with several books) and give them short plain names. A series can be on several shelves when that helps. Leave the shelves the reader keeps for their reading ("Reading", "To read", "Finished", favourites) as they are unless asked. Take a book off a shelf only when the reader wants that or it clearly moves.

Titles you propose for books are in natural English, faithful to the original, without a volume number or notes the original lacks.''';

  static final searchDefinition = mpa.ToolDefinition(
    name: searchTool,
    description:
        'Searches one site and returns the matching novels with their code, '
        'title, author, genre, status, chapter count, points, tags and the '
        'start of the synopsis. Only words, exclude_words, status, the '
        'chapter range and page work on every site; the other filters are '
        'for the sites they name.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'site': {
          'type': 'string',
          'enum': ['narou', 'kakuyomu', 'alphapolis', 'r18'],
          'description': 'Default narou.',
        },
        'words': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'Japanese words that must all appear in the title, synopsis or '
              'tags. One to three words work best.',
        },
        'exclude_words': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Japanese words that must not appear.',
        },
        'tags_only': {
          'type': 'boolean',
          'description': 'Match words and exclude_words against the tags only.',
        },
        'genres': {
          'type': 'array',
          'items': {'type': 'integer'},
          'description':
              'For site narou, genre codes (any of them): ${narouGenres.entries.map((e) => '${e.key} ${e.value}').join(', ')}.',
        },
        'kakuyomu_genres': {
          'type': 'array',
          'items': {'type': 'string', 'enum': kakuyomuGenres.keys.toList()},
          'description':
              'For site kakuyomu (any of them): ${kakuyomuGenres.entries.map((e) => '${e.key} ${e.value}').join(', ')}.',
        },
        'r18_sites': {
          'type': 'array',
          'items': {'type': 'integer'},
          'description':
              'For site r18: ${narouR18Sites.entries.map((e) => '${e.key} ${e.value}').join(', ')}.',
        },
        'status': {
          'type': 'string',
          'enum': narouStatuses.keys.toList(),
          'description': 'any means any serialized novel. Default any.',
        },
        'order': {
          'type': 'string',
          'enum': narouOrders.keys.toList(),
          'description': 'Default best_rated.',
        },
        'min_chapters': {'type': 'integer'},
        'max_chapters': {'type': 'integer'},
        'reincarnation': {
          'type': 'string',
          'enum': ['only', 'exclude'],
          'description': 'Reincarnated in another world (異世界転生).',
        },
        'transported': {
          'type': 'string',
          'enum': ['only', 'exclude'],
          'description': 'Transported to another world (異世界転移).',
        },
        'exclude_paused': {
          'type': 'boolean',
          'description': 'Leave out novels on long hiatus.',
        },
        'page': {
          'type': 'integer',
          'description': 'For kakuyomu and alphapolis: the page, from 1.',
        },
      },
    },
  );

  static final readDefinition = mpa.ToolDefinition(
    name: readTool,
    description:
        'Reads one novel from your search results: its full synopsis, tags '
        'and details, or the text of one chapter (in Japanese).',
    inputSchema: {
      'type': 'object',
      'properties': {
        'site': {
          'type': 'string',
          'enum': ['narou', 'kakuyomu', 'alphapolis', 'r18'],
        },
        'ncode': {'type': 'string'},
        'part': {
          'type': 'string',
          'enum': ['details', 'chapter'],
          'description': 'details: full synopsis and facts. chapter: text.',
        },
        'chapter': {
          'type': 'integer',
          'description': 'For part chapter: its number, from 1. Default 1.',
        },
      },
      'required': ['ncode', 'part'],
    },
  );

  static final clarifyDefinition = mpa.ToolDefinition(
    name: clarifyTool,
    description:
        'Asks the reader one short clarifying question, with quick-reply '
        'options, when the request is too vague to search well.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'question': {'type': 'string'},
        'options': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Two to five short answers the reader can tap.',
        },
      },
      'required': ['question', 'options'],
    },
  );

  static final submitDefinition = mpa.ToolDefinition(
    name: submitTool,
    description:
        'Shows the reader the novels that fit their request, best first.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'message': {
          'type': 'string',
          'description':
              'Optional: one or two sentences to the reader shown above the '
              'results, such as an assumption you made or what you could '
              'not find.',
        },
        'search_title': {
          'type': 'string',
          'description':
              'A short name for this search, 2 to 6 words, shown in the '
              "reader's list of saved searches.",
        },
        'results': {
          'type': 'array',
          'items': {
            'type': 'object',
            'properties': {
              'site': {
                'type': 'string',
                'enum': ['narou', 'kakuyomu', 'alphapolis', 'r18'],
              },
              'ncode': {'type': 'string'},
              'english_title': {'type': 'string'},
              'summary': {'type': 'string'},
              'tags': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'why': {'type': 'string'},
            },
            'required': [
              'site',
              'ncode',
              'english_title',
              'summary',
              'tags',
              'why',
            ],
          },
        },
      },
      'required': ['search_title', 'results'],
    },
  );
}
