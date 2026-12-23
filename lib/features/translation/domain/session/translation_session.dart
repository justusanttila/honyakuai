import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/database/app_database.dart';
import '../../../../core/language/language_profile.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../paragraphs/data/earlier_text.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../request/translation_request.dart';
import '../services/constants.dart';
import '../services/translation_engine.dart';
import '../services/translation_prompts.dart';
import '../services/translation_tools.dart';
import 'batch_sizing.dart';
import 'context_pruning.dart';
import 'context_usage.dart';
import 'translation_context_settings.dart';

/// The session's fixed system prompt for [pair]: the translation rules
/// without the per-batch parts, which arrive in each batch's message
/// instead.
String sessionSystemPromptFor(LanguagePair pair) =>
    TranslationPrompts.systemTemplate(pair)
        .replaceFirst(r'$glossaryLines', '')
        .replaceFirst(r'$englishSuggestions', '')
        .replaceFirst(r'$chapterTitlesSection', '')
        .replaceFirst(r'$pageModeInstructions', _sessionInstructions)
        .replaceFirst('Respond ONLY with valid JSON.', '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n');

const String _sessionInstructions = '''
HOW THIS SESSION WORKS:
- You translate one book batch by batch in this conversation. Earlier batches and your translations of them stay above as context: keep names, terms, voice and tone consistent with them. Never translate an earlier batch again unless asked.
- Each batch arrives as {"pages": {"p0": "...", ...}} with any glossary entries it needs. Glossary entries given earlier in the conversation still apply.
- Paragraphs are numbered ⟦1⟧, ⟦2⟧, ... within each batch. Keep every marker in front of its own paragraph's translation. A sentence broken mid-way over two paragraphs may be translated once under a joined marker such as ⟦12+13⟧ (see the paragraph marker rules).
- Answer every batch by calling submit_translation with every page you were given, keyed exactly as in the input.
- The app checks each submission and saves the paragraphs that are right. If it reports a problem, call submit_translation again with only the paragraphs it names, under the same page keys and markers.''';

/// Translates batches inside one long conversation per book.
///
/// The user turn carries the source pages and any glossary entries not
/// given yet, the model answers with a `submit_translation` call, and the
/// tool result says whether the app accepted it. Earlier turns are never
/// edited, so each request repeats the previous one byte for byte plus the
/// new batch, and the provider serves that prefix from its prompt cache.
///
/// The conversation is kept in the order of the book, and a batch is asked
/// for after the turns that come before it there: translating chapter 3
/// again while chapter 50 is done gives the model chapters 1 and 2, not
/// the later ones. When what comes right before the batch is not in the
/// conversation, its translation goes along as context.
///
/// When the conversation would pass the context length, its oldest batches
/// are dropped in one go; the system message always stays.
class TranslationSessionService {
  TranslationSessionService({
    required this.aiService,
    required this.db,
    this.kind = translatorKind,
  });

  final AIService aiService;
  final AppDatabase db;

  /// Which of the book's stored conversations this one is.
  final String kind;

  /// The conversation of the runs, and that of a chapter translated again
  /// from Review, which can happen while a run goes on elsewhere in the
  /// book.
  static const translatorKind = 'translator';
  static const chapterKind = 'chapter_translator';

  /// Bumped when what the conversation teaches the model or how it is
  /// stored changes, so a stored session in the old format is not
  /// continued. 3: turns by paragraph, in the order of the book.
  static const format = 3;

  static const _seedHeader =
      'Earlier in this book, as the translation reads now, with the '
      "reader's corrections. Keep to its names, its voice and who does what "
      'to whom (context only; do not translate it again):';

  /// Tokens left spare for what the estimate cannot see: the tool
  /// definition and the provider's own framing of messages.
  static const _margin = 600;

  Future<RequestOutput> translate({
    required String bookId,
    required TranslationRequest request,
    required List<GlossaryEntry> glossary,
    required TranslationContextSettings settings,
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    int maxRetries = translationMaxRetries,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) async {
    if (request.nothingToTranslate) return RequestProgress(request).finish();
    final systemPrompt = sessionSystemPromptFor(languages);
    final submitTool = submitTranslationToolFor(languages).definition;

    final relevant = TranslationEngine.filterRelevantGlossary(
      japaneseText: request.sourceText,
      fullGlossary: glossary,
    );
    final session = await _openSession(bookId, systemPrompt);

    // Text that was reset, or is translated again, leaves the
    // conversation: with its old translation still there the model would
    // mostly copy it, and later batches would follow a text that is gone.
    await _forgetReset(session, request);

    final place = request.place;
    var at = session.turns.indexWhere((t) => !t.isBefore(place));
    if (at < 0) at = session.turns.length;

    final earlier = await db.earlierText(
      bookId,
      place,
      minCharacters: _seedCharacters(settings, languages),
    );

    // Make room: when this batch would not fit, the oldest batches leave
    // the conversation in one go (see [ContextPruner]).
    final limit = settings.contextLength;
    final wholeInput = request.pagesJson();
    final budget = BatchSizing.outputBudget(
      sourceChars: wholeInput.length,
      contextLength: limit,
    );
    final reserve = ContextPruner.outputReserve(limit, budget);
    final context = session.context(at);
    final fitted = ContextPruner.fit(
      messages: context,
      groupStarts: session.starts(at),
      limit: limit,
      incoming: ContextPruner.estimateText(wholeInput) + reserve + _margin,
      knownTokens: session.knownTokens(at),
    );
    if (fitted.pruned) {
      AppLogger().i(
        'Translation session for $bookId would pass $limit tokens; dropped '
        'its ${fitted.droppedGroups} oldest batch(es), ~${fitted.tokens} '
        'tokens stay.',
      );
      session.drop(0, fitted.droppedGroups);
      at -= fitted.droppedGroups;
    }
    var contextTokens = fitted.tokens;

    final seedTokens = min(
      limit ~/ 4,
      limit -
          contextTokens -
          ContextPruner.estimateText(wholeInput) -
          reserve -
          _margin,
    );

    late List<GlossaryEntry> newGlossary;
    mpa.ChatMessage buildUserMessage({Set<int>? only, RequestProgress? now}) {
      final before = session.turns.take(at);
      newGlossary = session.unsentGlossary(relevant, before);
      // What the conversation covers is in front of the model already; the
      // text after that goes along.
      final covered = {for (final turn in before) ...turn.paragraphs};
      final unseen = earlier.sublist(
        earlier.lastIndexWhere((p) => covered.contains(p.id)) + 1,
      );
      return mpa.ChatMessage(
        role: 'user',
        content: _batchMessage(
          request: request,
          only: only,
          surroundings: request.surroundings(
            only: only,
            translationOf: now?.textOf,
          ),
          chapterTitles: chapterTitles,
          glossary: newGlossary,
          seed: _seedText(unseen, settings, seedTokens),
          languages: languages,
          summarized: now?.summarized ?? const {},
        ),
      );
    }

    final progress = RequestProgress(
      request,
      glossary: relevant,
      languages: languages,
      earlier: earlier,
    );
    // The batch's message, and after it the answers that brought something
    // with their tool results. They join the session only once the batch
    // ends, so a cancelled request leaves the stored conversation as it
    // was.
    var question = buildUserMessage();
    final kept = <mpa.ChatMessage>[];
    // The answer just refused, shown once so the model sees what to mend.
    var refused = const <mpa.ChatMessage>[];
    String? note;
    var shrunk = false;
    var inputTokens = 0;
    var outputTokens = 0;
    var cacheReadTokens = 0;
    int? reportedTokens;
    var lastCacheRead = 0;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        );
      }
      final asked = progress.open;
      List<mpa.ChatMessage> turnMessages() => [
        note != null && kept.isEmpty && refused.isEmpty
            ? mpa.ChatMessage(
                role: 'user',
                content: '${question.content}\n\n$note',
              )
            : question,
        ...kept,
        ...refused,
      ];
      var turns = turnMessages();
      var promptTokens = contextTokens + ContextPruner.estimate(turns);
      if (attempt > 0 && promptTokens + reserve > limit) {
        // No room to keep the earlier attempts in the conversation: ask
        // from a clean message for what is still open.
        question = buildUserMessage(only: asked, now: progress);
        kept.clear();
        refused = const [];
        turns = turnMessages();
        promptTokens = contextTokens + ContextPruner.estimate(turns);
      }
      final messages = [...session.context(at), ...turns];
      mpa.ToolTurn turn;
      try {
        turn = await aiService.runToolTurn(
          messages: messages,
          tools: [submitTool],
          requiredTool: submitTool.name,
          maxTokens: ContextPruner.outputRoom(
            limit: limit,
            promptTokens: promptTokens + _margin,
            wanted: budget,
          ),
          temperature: temperature,
          cancelToken: cancelToken,
        );
      } on ProviderContextTooLongError catch (e) {
        // The provider counts tokens differently from the estimate, and
        // the conversation no longer fits its window. Drop every earlier
        // batch once and ask again; a batch too large on its own fails.
        if (shrunk || at == 0) rethrow;
        shrunk = true;
        AppLogger().w(
          'A batch of $bookId was too long for the model ($e); dropped the '
          'earlier batches from the conversation and trying again.',
        );
        session.drop(0, at);
        at = 0;
        contextTokens = ContextPruner.estimate(session.context(0));
        question = buildUserMessage(only: asked, now: progress);
        kept.clear();
        refused = const [];
        attempt--;
        continue;
      } on mpa.ToolFailure catch (e) {
        // Nothing usable came back (usually a reply cut off mid-call), so
        // nothing is added to the conversation; the next attempt says why.
        // The tokens were still spent and billed.
        AppLogger().w('A batch of $bookId got no usable answer: $e');
        inputTokens += ContextPruner.estimate(messages);
        outputTokens += int.tryParse(e.context['outputTokens'] ?? '') ?? 0;
        progress.fail(e.message);
        reportedTokens = null;
        note =
            'Your previous answer to this batch failed: ${e.message} Keep the '
            'answer complete but compact.';
        continue;
      }

      inputTokens += turn.inputTokens ?? ContextPruner.estimate(messages);
      outputTokens += turnOutputTokens(turn);
      cacheReadTokens += turn.cacheReadInputTokens ?? 0;

      final answer = <mpa.ChatMessage>[
        mpa.ChatMessage(
          role: 'assistant',
          content: turn.text,
          toolCalls: turn.toolCalls,
          // Claude's thinking goes back with its turn, unchanged.
          thinkingBlocks: turn.thinkingBlocks,
        ),
      ];
      final call = turn.toolCalls
          .where((c) => c.name == submitTool.name)
          .firstOrNull;

      // Every call needs a result before the conversation can go on.
      for (final other in turn.toolCalls.where((c) => c != call)) {
        answer.add(
          mpa.ChatMessage.toolResult(
            toolCallId: other.id,
            content: 'Unknown tool. Use submit_translation.',
            isError: true,
          ),
        );
      }

      if (call == null) {
        progress.fail('The model answered without calling submit_translation.');
        reportedTokens = null;
        refused = [
          ...answer,
          mpa.ChatMessage(
            role: 'user',
            content: 'Submit this batch by calling submit_translation.',
          ),
        ];
        continue;
      }

      final wasClean = refused.isEmpty && turns.first == question;
      final report = progress.add(
        call.arguments,
        asked: asked,
        stopReason: turn.stopReason,
      );
      final done = progress.open.isEmpty;
      answer.add(
        mpa.ChatMessage.toolResult(
          toolCallId: call.id,
          content: _toolResultText(
            report,
            done: done,
            more: attempt < maxRetries,
          ),
          isError: !done,
        ),
      );
      if (report.accepted.isEmpty) {
        refused = answer;
        reportedTokens = null;
        continue;
      }
      kept.addAll(answer);
      refused = const [];
      // The whole prompt plus the answer, counted the same way for every
      // provider. It covers refused attempts too, so it is used only when
      // there were none before this answer.
      reportedTokens = wasClean ? turnContextTokens(turn) : null;
      lastCacheRead = turn.cacheReadInputTokens ?? 0;
      if (done) break;
    }

    if (kept.isNotEmpty) {
      // Only the batch and the answers that were used stay in the
      // conversation: refused ones would cost tokens on every later request
      // and show the model answers that were wrong.
      final messages = [question, ...kept];
      final turn = _Turn(
        messages: messages,
        place: place,
        end: request.paragraphs.last.chapterIndex,
        paragraphs: {
          for (final p in progress.finish().translated)
            for (final row in p.rows) row.id,
        },
        glossary: session.fingerprints(newGlossary),
        tokens:
            reportedTokens ?? contextTokens + ContextPruner.estimate(messages),
        reported: reportedTokens != null,
      );
      session.insert(at, turn);
      session.contextTokens = turn.tokens;
      session.contextReported = turn.reported;
      session.lastCacheRead = turn.reported ? lastCacheRead : 0;
    }
    // A batch that failed leaves the conversation as it was; the next try
    // at it starts clean.
    await _save(session);

    return progress.finish(
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      cacheReadTokens: cacheReadTokens,
    );
  }

  /// Takes out of [session] every turn with a paragraph [request] asks for
  /// or that has no translation now. The provider's cache still serves what
  /// comes before the first one taken out.
  Future<void> _forgetReset(
    _Session session,
    TranslationRequest request,
  ) async {
    if (session.turns.isEmpty) return;
    final asked = {for (final p in request.paragraphs) p.id};
    final translated = await db.paragraphsDao.withTranslation({
      for (final t in session.turns) ...t.paragraphs,
    });
    var forgotten = 0;
    for (var i = session.turns.length - 1; i >= 0; i--) {
      final ids = session.turns[i].paragraphs;
      if (ids.any(asked.contains) || !ids.every(translated.contains)) {
        session.drop(i, i + 1, counted: false);
        forgotten++;
      }
    }
    if (forgotten == 0) return;
    AppLogger().i(
      'Translation session for ${session.bookId} forgot $forgotten batches '
      'that are to be translated again.',
    );
  }

  /// Ends the book's session; the next batch starts a fresh one, from the
  /// text as it is then. Every run begins with this: the conversation holds
  /// the answers as the model gave them, so going on with an old one would
  /// hide what was corrected since from the chapters that follow.
  Future<void> reset(String bookId) =>
      db.aiSessionsDao.deleteSessions(bookId, kind);

  /// About how much text the seed holds: as much as the chosen number of
  /// batches at the current size.
  static int _seedCharacters(
    TranslationContextSettings settings,
    LanguagePair languages,
  ) {
    final batches = settings.seed == SessionSeed.none
        ? 1
        : settings.seedBatches.clamp(1, 20);
    return batches *
        settings.batchAnswerTokens ~/
        BatchMeasure.tokensPerCharacter(languages.target.script);
  }

  /// Context for a batch from the text right before it: cut from the front
  /// when it would take more than [maxTokens], since the most recent text
  /// helps most.
  static String? _seedText(
    List<ChapterParagraph> earlier,
    TranslationContextSettings settings,
    int maxTokens,
  ) {
    if (settings.seed == SessionSeed.none ||
        settings.seedBatches <= 0 ||
        maxTokens <= 0) {
      return null;
    }
    final blocks = <String>[];
    var tokens = 0;
    int? chapter;
    for (final p in earlier.reversed) {
      final block = settings.seed == SessionSeed.pairs
          ? 'JA: ${p.source}\nEN: ${p.translation}'
          : p.translation!;
      tokens += ContextPruner.estimateText(block);
      if (blocks.isNotEmpty && tokens > maxTokens) break;
      if (chapter != null && chapter != p.chapterIndex) {
        blocks.add('--- Chapter ${chapter + 1} ---');
      }
      chapter = p.chapterIndex;
      blocks.add(block);
    }
    if (chapter == null) return null;
    blocks.add('--- Chapter ${chapter + 1} ---');
    return '$_seedHeader\n${blocks.reversed.join('\n')}';
  }

  String _batchMessage({
    required TranslationRequest request,
    required List<String> chapterTitles,
    required List<GlossaryEntry> glossary,
    Set<int>? only,
    String? surroundings,
    String? seed,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
    Set<int> summarized = const {},
  }) {
    final buffer = StringBuffer();
    if (seed != null) {
      buffer
        ..writeln(seed)
        ..writeln();
    }
    final chapters = [for (final part in request.parts) part.chapter.number];
    buffer.writeln(
      chapters.length == 1
          ? 'Next: chapter ${chapters.single}.'
          : 'Next: chapters ${chapters.first} to ${chapters.last}.',
    );
    if (chapterTitles.isNotEmpty) {
      buffer.writeln(
        '${TranslationPrompts.named('Chapter titles in this batch (use these English titles): ', languages)}'
        '${chapterTitles.join(' | ')}',
      );
    }
    if (glossary.isNotEmpty) {
      buffer.writeln('Glossary (use exactly):');
      for (final g in glossary) {
        buffer.writeln(
          g.term.isEmpty
              ? '- ${g.preferredEnglish} ${TranslationPrompts.named('(keep this English name exactly)', languages)}'
              : '- ${glossaryLine(g)}',
        );
      }
    }
    if (surroundings != null) {
      buffer
        ..writeln()
        ..writeln(surroundingsHeader)
        ..writeln(surroundings);
    }
    if (request.titleQuestion case final question?) {
      buffer
        ..writeln()
        ..writeln(question);
    }
    if (request.summaryQuestion(languages, except: summarized)
        case final question?) {
      buffer
        ..writeln()
        ..writeln(question);
    }
    buffer
      ..writeln()
      ..write(request.pagesJson(only));
    return buffer.toString();
  }

  static String _toolResultText(
    AnswerReport report, {
    required bool done,
    required bool more,
  }) {
    if (done) return 'Saved.';
    final problems = report.problems.map((p) => '- $p').join('\n');
    if (report.accepted.isEmpty) {
      return 'Nothing was saved:\n$problems\n'
          '${more ? 'Call submit_translation again with every paragraph asked for.' : 'It will be asked for again later.'}';
    }
    return 'Saved, except:\n$problems\n'
        '${more ? 'Call submit_translation again with only these paragraphs, under the same page keys and markers.' : 'They will be asked for again later.'}';
  }

  Future<_Session> _openSession(String bookId, String systemPrompt) async {
    final row = await db.aiSessionsDao.activeSession(bookId, kind);
    if (row != null) {
      final session = _Session.fromRow(row);
      // Caches and tool-call formats belong to one model, and the rules to
      // one pair of languages: a book whose language changed starts over.
      if (session.model == aiService.model &&
          session.provider == aiService.provider.name &&
          session.format == format &&
          session.system.content == systemPrompt) {
        return session;
      }
      await db.aiSessionsDao.deleteSessions(bookId, kind);
    }
    final session = _Session(
      id: 0,
      bookId: bookId,
      model: aiService.model,
      provider: aiService.provider.name,
      format: format,
      system: mpa.ChatMessage(role: 'system', content: systemPrompt),
    );
    session.id = await db.aiSessionsDao.startSession(
      bookId,
      kind,
      messages: session.encodeMessages(),
      state: session.encodeState(),
    );
    return session;
  }

  Future<void> _save(_Session session) => db.aiSessionsDao.saveSession(
    session.id,
    messages: session.encodeMessages(),
    state: session.encodeState(),
  );
}

/// One batch in the conversation: its message, and the answers used.
class _Turn {
  _Turn({
    required this.messages,
    required this.place,
    required this.end,
    required this.paragraphs,
    required this.glossary,
    this.tokens = 0,
    this.reported = false,
  });

  final List<mpa.ChatMessage> messages;

  /// Where in the book the batch starts, and the chapter it ends in.
  final ({int chapterIndex, int number}) place;
  final int end;

  /// The rows it translated.
  final Set<int> paragraphs;

  /// The glossary entries given with it, by term, with a fingerprint of
  /// what was said so a changed entry is given again.
  final Map<String, String> glossary;

  /// The size of the conversation up to and including this turn; 0 once
  /// something before it changed.
  int tokens;

  /// Whether [tokens] is the provider's own count (else an estimate from
  /// the characters).
  bool reported;

  bool isBefore(({int chapterIndex, int number}) other) =>
      place.chapterIndex < other.chapterIndex ||
      (place.chapterIndex == other.chapterIndex && place.number < other.number);
}

class _Session {
  _Session({
    required this.id,
    required this.bookId,
    required this.model,
    required this.provider,
    required this.system,
    required this.format,
    List<_Turn>? turns,
    this.contextTokens = 0,
    this.contextReported = false,
    this.lastCacheRead = 0,
    this.droppedBatches = 0,
  }) : turns = turns ?? [];

  factory _Session.fromRow(AiSessionRow row) {
    final state = _object(row.state);
    final raw = jsonDecode(row.messages);
    final messages = [
      if (raw is List)
        for (final m in raw)
          if (m is Map) mpa.ChatMessage.fromJson(Map<String, dynamic>.from(m)),
    ];
    int number(Object? value) => (value as num?)?.toInt() ?? 0;
    final turns = <_Turn>[];
    var next = 1;
    for (final t in state['turns'] as List? ?? const []) {
      if (t is! Map) continue;
      final count = number(t['messages']);
      if (next + count > messages.length) break;
      turns.add(
        _Turn(
          messages: messages.sublist(next, next + count),
          place: (
            chapterIndex: number(t['chapter']),
            number: number(t['paragraph']),
          ),
          end: number(t['end']),
          paragraphs: {
            for (final id in t['rows'] as List? ?? const []) number(id),
          },
          glossary: {
            for (final e in (t['glossary'] as Map? ?? const {}).entries)
              '${e.key}': '${e.value}',
          },
          tokens: number(t['tokens']),
          reported: t['reported'] == true,
        ),
      );
      next += count;
    }
    return _Session(
      id: row.id,
      bookId: row.bookId,
      model: state['model'] as String? ?? '',
      provider: state['provider'] as String? ?? '',
      format: number(state['format']),
      system:
          messages.firstOrNull ?? mpa.ChatMessage(role: 'system', content: ''),
      turns: turns,
      contextTokens: number(state['contextTokens']),
      contextReported: state['contextReported'] == true,
      lastCacheRead: number(state['lastCacheRead']),
      droppedBatches: number(state['droppedBatches']),
    );
  }

  int id;
  final String bookId;
  final String model;
  final String provider;
  final int format;
  final mpa.ChatMessage system;

  /// The batches in the order of the book.
  final List<_Turn> turns;

  /// The size of the last request's conversation, with its answer.
  int contextTokens;
  bool contextReported;

  /// Tokens the last request read from the prompt cache.
  int lastCacheRead;

  /// Batches pruned from this conversation so far.
  int droppedBatches;

  /// The conversation a batch at place [at] among the turns gets.
  List<mpa.ChatMessage> context(int at) => [
    system,
    for (final turn in turns.take(at)) ...turn.messages,
  ];

  /// Where each turn starts in [context].
  List<int> starts(int at) {
    final result = <int>[];
    var next = 1;
    for (final turn in turns.take(at)) {
      result.add(next);
      next += turn.messages.length;
    }
    return result;
  }

  /// The size of [context] as the provider counted it, when it did.
  int? knownTokens(int at) {
    if (at == 0) return null;
    final last = turns[at - 1];
    return last.tokens > 0 ? last.tokens : null;
  }

  void insert(int at, _Turn turn) {
    turns.insert(at, turn);
    _recount(at + 1);
  }

  /// Takes turns [from] up to [to] out.
  void drop(int from, int to, {bool counted = true}) {
    if (from == to) return;
    turns.removeRange(from, to);
    if (counted) droppedBatches += to - from;
    _recount(from);
  }

  void _recount(int from) {
    for (final turn in turns.skip(from)) {
      turn
        ..tokens = 0
        ..reported = false;
    }
  }

  static String _fingerprint(GlossaryEntry e) =>
      '${e.preferredEnglish}|${e.gender ?? ''}|${e.notes ?? ''}';

  static String _key(GlossaryEntry e) =>
      e.term.isEmpty ? 'en:${e.preferredEnglish}' : e.term;

  Map<String, String> fingerprints(List<GlossaryEntry> entries) => {
    for (final e in entries) _key(e): _fingerprint(e),
  };

  /// Those of [relevant] the turns [before] did not give as they are now.
  List<GlossaryEntry> unsentGlossary(
    List<GlossaryEntry> relevant,
    Iterable<_Turn> before,
  ) {
    final sent = {for (final turn in before) ...turn.glossary};
    return [
      for (final e in relevant)
        if (sent[_key(e)] != _fingerprint(e)) e,
    ];
  }

  String encodeMessages() =>
      jsonEncode([for (final m in context(turns.length)) m.toJson()]);

  String encodeState() => jsonEncode({
    'model': model,
    'provider': provider,
    'format': format,
    'turns': [
      for (final turn in turns)
        {
          'messages': turn.messages.length,
          'chapter': turn.place.chapterIndex,
          'paragraph': turn.place.number,
          'end': turn.end,
          'rows': turn.paragraphs.toList(),
          if (turn.glossary.isNotEmpty) 'glossary': turn.glossary,
          'tokens': turn.tokens,
          'reported': turn.reported,
        },
    ],
    'contextTokens': contextTokens,
    'contextReported': contextReported,
    'lastCacheRead': lastCacheRead,
    'droppedBatches': droppedBatches,
  });

  static Map<String, dynamic> _object(String json) {
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } on FormatException {
      return {};
    }
  }
}
