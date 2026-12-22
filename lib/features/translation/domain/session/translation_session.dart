import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/database/app_database.dart';
import '../../../../core/language/language_profile.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../review/domain/batch_document.dart';
import '../../../review/domain/translation_issue.dart';
import '../services/constants.dart';
import '../services/translation_engine.dart';
import '../services/translation_prompts.dart';
import '../services/translation_tools.dart';
import 'batch_sizing.dart';
import 'context_pruning.dart';
import 'context_usage.dart';
import 'translation_context_settings.dart';

/// The `submit_translation` tool as the session uses it for [pair].
mpa.ToolDefinition sessionSubmitToolFor(LanguagePair pair) =>
    pair.isJapaneseToEnglish
    ? sessionSubmitTool
    : mpa.ToolDefinition(
        name: sessionSubmitTool.name,
        description: TranslationPrompts.named(
          sessionSubmitTool.description,
          pair,
        ),
        inputSchema: {
          ...sessionSubmitTool.inputSchema,
          'properties': {
            ...(sessionSubmitTool.inputSchema['properties'] as Map),
            'glossary_entries': glossaryEntriesSchemaFor(pair),
          },
        },
      );

/// The `submit_translation` tool as the session uses it. Its schema never
/// changes between batches: tools sit at the start of the prompt, so a
/// schema that named each batch's pages would throw the whole cache away
/// on every request.
final mpa.ToolDefinition sessionSubmitTool = mpa.ToolDefinition(
  name: 'submit_translation',
  description:
      'Submit the English translation of the current batch: every page you '
      'were given, keyed exactly as in the input (p0, p1, ...), together '
      'with glossary entries that are new or changed.',
  inputSchema: {
    'type': 'object',
    'properties': {
      'pages': {
        'type': 'object',
        'description':
            'Translated Markdown for each input page, with every ⟦n⟧ '
            'paragraph marker kept.',
        'additionalProperties': {'type': 'string'},
      },
      'glossary_entries': {
        'type': 'array',
        'description':
            'Glossary terms that are NEW or CHANGED in this batch. Empty '
            'array when there are none.',
        'items': {
          'type': 'object',
          'properties': {
            'term': {'type': 'string'},
            'preferred_en': {'type': 'string'},
            'notes': {
              'type': ['string', 'null'],
            },
          },
          'required': ['term', 'preferred_en', 'notes'],
          'additionalProperties': false,
        },
      },
    },
    'required': ['pages', 'glossary_entries'],
    'additionalProperties': false,
  },
);

/// The session's fixed system prompt for [pair]: the translation rules
/// without the per-batch parts, which arrive in each batch's message
/// instead.
String sessionSystemPromptFor(LanguagePair pair) => pair.isJapaneseToEnglish
    ? sessionSystemPrompt
    : _sessionPrompt(TranslationPrompts.systemTemplate(pair));

/// [sessionSystemPromptFor] Japanese into English.
final String sessionSystemPrompt = _sessionPrompt(
  markdownTranslationSystemPromptTemplate,
);

String _sessionPrompt(String template) => template
    .replaceFirst(r'$glossaryLines', '')
    .replaceFirst(r'$englishSuggestions', '')
    .replaceFirst(r'$chapterTitlesSection', '')
    .replaceFirst(r'$overallSummary', '')
    .replaceFirst(r'$priorSummariesText', '')
    .replaceFirst(r'$pageModeInstructions', _sessionInstructions)
    .replaceFirst('Respond ONLY with valid JSON.', '')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n');

const String _sessionInstructions = '''
HOW THIS SESSION WORKS:
- You translate one book batch by batch in this conversation. Earlier batches and your translations of them stay above as context: keep names, terms, voice and tone consistent with them. Never translate an earlier batch again unless asked.
- Each batch arrives as {"pages": {"p0": "...", ...}} with any glossary entries it needs. Glossary entries given earlier in the conversation still apply.
- Paragraphs are numbered ⟦1⟧, ⟦2⟧, ... within each batch. Keep every marker in front of its own paragraph's translation. A sentence broken mid-way over two paragraphs may be translated once under a joined marker such as ⟦12+13⟧ (see the paragraph marker rules).
- Answer every batch by calling submit_translation with every page you were given, keyed exactly as in the input.
- The app checks each submission. If it reports a problem, call submit_translation again with the whole corrected batch.''';

/// Translates batches inside one long conversation per book.
///
/// Every batch is appended: the user turn carries the source pages and any
/// glossary entries not given yet, the model answers with a
/// `submit_translation` call, and the tool result says whether the app
/// accepted it. Earlier turns are never edited, so each request repeats the
/// previous one byte for byte plus the new batch, and the provider serves
/// that prefix from its prompt cache. When the conversation would pass the
/// context length, its oldest batches are dropped in one go; the system
/// message always stays.
class TranslationSessionService {
  TranslationSessionService({required this.aiService, required this.db});

  final AIService aiService;
  final AppDatabase db;

  static const kind = 'translator';

  /// Bumped when what the conversation teaches the model changes, so a
  /// stored session in the old format is not continued. 2: ⟦n⟧ paragraph
  /// markers.
  static const format = 2;

  /// What the seed of a new session starts with.
  static const _seedHeader =
      'Earlier in this book, as you translated it (context only; do not '
      'translate it again):';

  /// Tokens left spare for what the estimate cannot see: the tool
  /// definition and the provider's own framing of messages.
  static const _margin = 600;

  Future<TranslationResult> translateBatch({
    required String bookId,
    required int batchIndex,
    required String batchText,
    required List<GlossaryEntry> glossary,
    required TranslationContextSettings settings,
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    int maxRetries = translationMaxRetries,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) async {
    final prepared = PreparedBatch.fromBatchText(batchText);
    if (prepared.nothingToTranslate) {
      return TranslationResult.fromOutput(
        TranslationEngine.untranslatedBatch(
          prepared,
          batchIndex,
          languages: languages,
        ),
      );
    }
    final systemPrompt = sessionSystemPromptFor(languages);
    final submitTool = sessionSubmitToolFor(languages);

    final relevant = TranslationEngine.filterRelevantGlossary(
      japaneseText: prepared.sourceText,
      fullGlossary: glossary,
    );

    var session = await _openSession(bookId, systemPrompt);
    if (session.isNew) {
      session = await _startSession(
        bookId,
        batchIndex,
        settings,
        systemPrompt,
      );
    }

    // A batch that was reset, or is translated again, leaves the
    // conversation: with its old translation still there the model would
    // mostly copy it, and later batches would follow a text that is gone.
    await _forgetReset(session, batchIndex);

    // Make room: when this batch would not fit, the oldest batches leave
    // the conversation in one go (see [ContextPruner]).
    final limit = settings.contextLength;
    final budget = BatchSizing.outputBudget(
      sourceChars: prepared.modelInput.length,
      contextLength: limit,
    );
    final reserve = ContextPruner.outputReserve(limit, budget);
    final fitted = ContextPruner.fit(
      messages: session.messages,
      groupStarts: _batchStarts(session.messages),
      limit: limit,
      incoming:
          ContextPruner.estimateText(prepared.modelInput) + reserve + _margin,
      knownTokens: session.contextTokens > 0 ? session.contextTokens : null,
    );
    if (fitted.pruned) {
      AppLogger().i(
        'Translation session for $bookId would pass $limit tokens; dropped '
        'its ${fitted.droppedGroups} oldest batch(es), ~${fitted.tokens} '
        'tokens stay.',
      );
      session.messages
        ..clear()
        ..addAll(fitted.messages);
      session.batches.removeRange(
        0,
        fitted.droppedGroups.clamp(0, session.batches.length),
      );
      session.droppedBatches += fitted.droppedGroups;
      session.contextReported = false;
      // Glossary entries given in the dropped part are gone with it; the
      // ones this batch needs are given again.
      session.sentGlossary.clear();
    }
    session.contextTokens = fitted.tokens;

    final previousBatch = await _previousBatch(bookId, batchIndex);
    var newGlossary = session.unsentGlossary(relevant);
    mpa.ChatMessage buildUserMessage() => mpa.ChatMessage(
      role: 'user',
      content: _batchMessage(
        batchIndex: batchIndex,
        prepared: prepared,
        chapterTitles: chapterTitles,
        glossary: newGlossary,
        seed: _fitSeed(session.pendingSeed, limit),
        languages: languages,
      ),
    );
    var userMessage = buildUserMessage();
    var shrunk = false;

    // Turns of this batch; added to the session only once the batch ends,
    // so a cancelled request leaves the stored conversation untouched.
    final turns = <mpa.ChatMessage>[userMessage];
    BatchOutput? best;
    /// The accepted answer and its tool results.
    List<mpa.ChatMessage>? acceptedTurns;
    var inputTokens = 0;
    var outputTokens = 0;
    var cacheReadTokens = 0;
    int? lastPromptTokens;
    var lastCacheRead = 0;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        );
      }
      var promptTokens = session.contextTokens + ContextPruner.estimate(turns);
      if (attempt > 0 && promptTokens + reserve > limit) {
        // No room to keep the rejected attempts in the conversation: ask
        // again from the batch itself, saying what was wrong.
        final errors = best == null
            ? ''
            : best.issues
                  .where((i) => i.severity == IssueSeverity.error)
                  .map((i) => i.describe())
                  .join('; ');
        turns
          ..clear()
          ..add(
            mpa.ChatMessage(
              role: 'user',
              content:
                  '${userMessage.content}\n\nYour previous answer to this '
                  'batch was rejected${errors.isEmpty ? '' : ': $errors'}. '
                  'Send the whole corrected batch.',
            ),
          );
        promptTokens = session.contextTokens + ContextPruner.estimate(turns);
      }
      final messages = [...session.messages, ...turns];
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
        if (shrunk || !_dropEarlierBatches(session)) rethrow;
        shrunk = true;
        AppLogger().w(
          'Batch $batchIndex was too long for the model ($e); dropped the '
          'earlier batches from the conversation and trying again.',
        );
        newGlossary = session.unsentGlossary(relevant);
        userMessage = buildUserMessage();
        turns
          ..clear()
          ..add(userMessage);
        best = null;
        attempt--;
        continue;
      } on mpa.ToolFailure catch (e) {
        // Nothing usable came back (usually a reply cut off mid-call), so
        // nothing is added to the conversation; the next attempt says why.
        // The tokens were still spent and billed.
        AppLogger().w('Batch $batchIndex session attempt failed: $e');
        inputTokens += _estimate(messages);
        outputTokens += int.tryParse(e.context['outputTokens'] ?? '') ?? 0;
        final failed = TranslationEngine.failedBatch(
          prepared,
          batchIndex,
          e.message,
          languages: languages,
        );
        if (best == null || failed.errorCount < best.errorCount) best = failed;
        turns[0] = mpa.ChatMessage(
          role: 'user',
          content:
              '${userMessage.content}\n\nYour previous answer to this batch failed: '
              '${e.message} Keep the answer complete but compact.',
        );
        continue;
      }

      final reported = turn.inputTokens;
      inputTokens += reported ?? _estimate(messages);
      outputTokens += turnOutputTokens(turn);
      cacheReadTokens += turn.cacheReadInputTokens ?? 0;
      // The whole prompt plus the answer, counted the same way for every
      // provider (OpenAI's prompt count already includes the cache;
      // Anthropic's leaves it out).
      final context = turnContextTokens(turn);
      if (context != null) {
        lastPromptTokens = context;
        lastCacheRead = turn.cacheReadInputTokens ?? 0;
      }

      final assistantAt = turns.length;
      turns.add(
        mpa.ChatMessage(
          role: 'assistant',
          content: turn.text,
          toolCalls: turn.toolCalls,
          // Claude's thinking goes back with its turn, unchanged.
          thinkingBlocks: turn.thinkingBlocks,
        ),
      );
      final call = turn.toolCalls
          .where((c) => c.name == submitTool.name)
          .firstOrNull;

      // Every call needs a result before the conversation can go on.
      for (final other in turn.toolCalls.where((c) => c != call)) {
        turns.add(
          mpa.ChatMessage.toolResult(
            toolCallId: other.id,
            content: 'Unknown tool. Use submit_translation.',
            isError: true,
          ),
        );
      }

      if (call == null) {
        final failed = TranslationEngine.failedBatch(
          prepared,
          batchIndex,
          'The model answered without calling submit_translation.',
          languages: languages,
        );
        if (best == null || failed.errorCount < best.errorCount) best = failed;
        turns.add(
          mpa.ChatMessage(
            role: 'user',
            content: 'Submit this batch by calling submit_translation.',
          ),
        );
        continue;
      }

      final output = TranslationEngine.finishBatch(
        prepared,
        batchIndex: batchIndex,
        answer: call.arguments,
        relevantGlossary: relevant,
        stopReason: turn.stopReason,
        languages: languages,
        previousBatch: previousBatch,
      );
      if (best == null || output.errorCount <= best.errorCount) best = output;
      final retry = output.hasErrors && attempt < maxRetries;
      turns.add(
        mpa.ChatMessage.toolResult(
          toolCallId: call.id,
          content: _toolResultText(batchIndex, output, retry: retry),
          isError: output.hasErrors,
        ),
      );
      if (!output.hasErrors) {
        acceptedTurns = turns.sublist(assistantAt);
        break;
      }
    }

    if (best != null && !best.hasErrors && acceptedTurns != null) {
      // Only the batch and the accepted answer stay in the conversation:
      // rejected attempts would cost tokens on every later request and
      // show the model answers that were wrong.
      final kept = [userMessage, ...acceptedTurns];
      session.messages.addAll(kept);
      session.markSent(newGlossary);
      session.pendingSeed = null;
      // The provider's count covers the rejected attempts too, so it is
      // used only when there were none.
      final reportedFits =
          lastPromptTokens != null && kept.length == turns.length;
      session.contextTokens = reportedFits
          ? lastPromptTokens
          : session.contextTokens + _estimate(kept);
      session.contextReported = reportedFits;
      session.lastCacheRead = reportedFits ? lastCacheRead : 0;
      session.batches.add(batchIndex);
    }
    // A batch that failed leaves the conversation as it was; the next try
    // at it starts clean.
    await _save(session);

    return TranslationResult.fromOutput(
      best!,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      cacheReadTokens: cacheReadTokens,
    );
  }

  /// Takes [batchIndex] and every batch without a translation now out of
  /// [session]. The provider's cache still serves what comes before the
  /// first one taken out.
  Future<void> _forgetReset(_Session session, int batchIndex) async {
    final starts = _batchStarts(session.messages);
    if (starts.isEmpty) return;
    final translated = {
      for (final row
          in await db
              .customSelect(
                'SELECT batch_index, is_translated FROM batches '
                'WHERE book_id = ?',
                variables: [Variable.withString(session.bookId)],
              )
              .get())
        row.read<int>('batch_index'): row.read<bool>('is_translated'),
    };
    final kept = session.messages.sublist(0, starts.first);
    final forgotten = <int>{};
    for (var i = 0; i < starts.length; i++) {
      final number = _batchNumber(session.messages[starts[i]]);
      if (number != null &&
          (number == batchIndex ||
              (translated.isNotEmpty && translated[number] != true))) {
        forgotten.add(number);
        continue;
      }
      final end = i + 1 < starts.length
          ? starts[i + 1]
          : session.messages.length;
      kept.addAll(session.messages.sublist(starts[i], end));
    }
    if (forgotten.isEmpty) return;
    session.messages
      ..clear()
      ..addAll(kept);
    session.batches.removeWhere(forgotten.contains);
    // Glossary entries given with those batches are gone too.
    session.sentGlossary.clear();
    session.contextTokens = _estimate(session.messages);
    session.contextReported = false;
    AppLogger().i(
      'Translation session for ${session.bookId} forgot batches '
      '${forgotten.join(', ')}, which are to be translated again.',
    );
  }

  static final _batchLine = RegExp(r'^Batch (\d+)\.$', multiLine: true);

  /// The number of the batch the user message [message] gave.
  static int? _batchNumber(mpa.ChatMessage message) {
    final match = _batchLine.allMatches(message.content).lastOrNull;
    return match == null ? null : int.parse(match.group(1)!);
  }

  /// The translation of the batch before [batchIndex], which the model has
  /// in front of it.
  Future<BatchDocument?> _previousBatch(String bookId, int batchIndex) async {
    final row = await db.batchesDao.getBatchByBookAndIndex(
      bookId,
      batchIndex - 1,
    );
    if (row == null ||
        !row.isTranslated ||
        row.batchType == 'metadata' ||
        row.translatedMarkdown == '[]') {
      return null;
    }
    return BatchDocument.decode(
      batchIndex: row.batchIndex,
      sourceJson: row.sourceMarkdown,
      translatedJson: row.translatedMarkdown,
    );
  }

  /// Drops every batch from [session], keeping the system message.
  /// False when there was nothing to drop.
  bool _dropEarlierBatches(_Session session) {
    final starts = _batchStarts(session.messages);
    if (starts.isEmpty) return false;
    session.messages.removeRange(starts.first, session.messages.length);
    session.droppedBatches += session.batches.length;
    session.batches.clear();
    session.sentGlossary.clear();
    session.contextTokens = _estimate(session.messages);
    session.contextReported = false;
    return true;
  }

  /// Ends the book's session; the next batch starts a fresh one.
  Future<void> reset(String bookId) =>
      db.aiSessionsDao.closeSessions(bookId, kind);

  int _estimate(List<mpa.ChatMessage> messages) =>
      ContextPruner.estimate(messages);

  /// Where each batch begins in the conversation: its user message, which
  /// always ends with the pages to translate.
  static List<int> _batchStarts(List<mpa.ChatMessage> messages) => [
    for (var i = 0; i < messages.length; i++)
      if (messages[i].role == 'user' &&
          messages[i].content.contains('{"pages":'))
        i,
  ];

  /// The seed, cut from the front when it would take more than a quarter
  /// of the context: the most recent text helps most.
  static String? _fitSeed(String? seed, int limit) {
    if (seed == null) return null;
    final maxChars = (limit * 0.25 * ContextPruner.charsPerToken).floor();
    if (seed.length <= maxChars) return seed;
    final cut = seed.indexOf('\n', seed.length - maxChars);
    return '$_seedHeader\n'
        '${seed.substring(cut < 0 ? seed.length - maxChars : cut + 1)}';
  }

  String _batchMessage({
    required int batchIndex,
    required PreparedBatch prepared,
    required List<String> chapterTitles,
    required List<GlossaryEntry> glossary,
    String? seed,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final buffer = StringBuffer();
    if (seed != null && seed.isNotEmpty) {
      buffer
        ..writeln(seed)
        ..writeln();
    }
    buffer.writeln('Batch $batchIndex.');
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
              : '- ${g.term} → ${g.preferredEnglish}'
                    '${g.notes != null && g.notes!.isNotEmpty ? ' (${g.notes})' : ''}',
        );
      }
    }
    buffer
      ..writeln()
      ..write(jsonEncode({'pages': prepared.pagesToSend}));
    return buffer.toString();
  }

  String _toolResultText(int batchIndex, BatchOutput output, {required bool retry}) {
    if (!output.hasErrors) {
      final warnings = output.issues
          .where((i) => i.severity == IssueSeverity.warning)
          .toList();
      if (warnings.isEmpty) return 'Saved batch $batchIndex.';
      final listed = warnings.take(8).map((i) => '- ${i.describe()}').join('\n');
      return 'Saved batch $batchIndex. A person will review these:\n$listed';
    }
    final errors = output.issues
        .where((i) => i.severity == IssueSeverity.error)
        .map((i) => '- ${i.describe()}')
        .join('\n');
    return retry
        ? 'Rejected batch $batchIndex:\n$errors\n'
              'Call submit_translation again with the whole corrected batch.'
        : 'Rejected batch $batchIndex:\n$errors\nIt will be retried later.';
  }

  Future<_Session> _openSession(String bookId, String systemPrompt) async {
    final row = await db.aiSessionsDao.activeSession(bookId, kind);
    if (row == null) return _Session.empty(bookId);
    final session = _Session.fromRow(row);
    // Caches and tool-call formats belong to one model, and the rules to
    // one pair of languages: a book whose language changed starts over.
    if (session.model != aiService.model ||
        session.provider != aiService.provider.name ||
        session.format != format ||
        (session.messages.isNotEmpty &&
            session.messages.first.role == 'system' &&
            session.messages.first.content != systemPrompt)) {
      return _Session.empty(bookId);
    }
    return session;
  }

  Future<_Session> _startSession(
    String bookId,
    int batchIndex,
    TranslationContextSettings settings,
    String systemPrompt,
  ) async {
    final seed = await _seedText(bookId, batchIndex, settings);
    final session = _Session(
      id: 0,
      bookId: bookId,
      model: aiService.model,
      provider: aiService.provider.name,
      format: format,
      messages: [mpa.ChatMessage(role: 'system', content: systemPrompt)],
      pendingSeed: seed,
    );
    session.id = await db.aiSessionsDao.startSession(
      bookId,
      kind,
      messages: session.encodeMessages(),
      state: session.encodeState(),
    );
    return session;
  }

  /// Context for a new session from the batches just before [batchIndex].
  Future<String?> _seedText(
    String bookId,
    int batchIndex,
    TranslationContextSettings settings,
  ) async {
    if (settings.seed == SessionSeed.none || settings.seedBatches <= 0) {
      return null;
    }
    final batches = await db.batchesDao.getBatchesByBook(bookId);
    final earlier = batches
        .where(
          (b) =>
              b.batchType == 'content' &&
              b.batchIndex < batchIndex &&
              b.isTranslated &&
              b.translatedMarkdown != '[]',
        )
        .toList();
    if (earlier.isEmpty) return null;
    final recent = earlier.sublist(
      earlier.length > settings.seedBatches
          ? earlier.length - settings.seedBatches
          : 0,
    );
    final buffer = StringBuffer('$_seedHeader\n');
    for (final b in recent) {
      final doc = BatchDocument.decode(
        batchIndex: b.batchIndex,
        sourceJson: b.sourceMarkdown,
        translatedJson: b.translatedMarkdown,
      );
      buffer.writeln('--- Batch ${b.batchIndex} ---');
      for (final p in doc.paragraphs) {
        if (settings.seed == SessionSeed.pairs && p.source.isNotEmpty) {
          buffer.writeln('JA: ${p.source}');
          buffer.writeln('EN: ${p.translation ?? ''}');
        } else if (p.translation != null) {
          buffer.writeln(p.translation);
        }
      }
    }
    return buffer.toString().trimRight();
  }

  Future<void> _save(_Session session) => db.aiSessionsDao.saveSession(
    session.id,
    messages: session.encodeMessages(),
    state: session.encodeState(),
  );
}

class _Session {
  _Session({
    required this.id,
    required this.bookId,
    required this.model,
    required this.provider,
    required this.messages,
    this.format = 1,
    Map<String, String>? sentGlossary,
    List<int>? batches,
    this.contextTokens = 0,
    this.contextReported = false,
    this.lastCacheRead = 0,
    this.droppedBatches = 0,
    this.pendingSeed,
  }) : sentGlossary = sentGlossary ?? {},
       batches = batches ?? [];

  factory _Session.empty(String bookId) => _Session(
    id: 0,
    bookId: bookId,
    model: '',
    provider: '',
    messages: [],
  );

  factory _Session.fromRow(AiSessionRow row) {
    final state = _decodeObject(row.state);
    final rawMessages = jsonDecode(row.messages);
    return _Session(
      id: row.id,
      bookId: row.bookId,
      model: state['model'] as String? ?? '',
      provider: state['provider'] as String? ?? '',
      format: (state['format'] as num?)?.toInt() ?? 1,
      messages: [
        if (rawMessages is List)
          for (final m in rawMessages)
            if (m is Map) mpa.ChatMessage.fromJson(Map<String, dynamic>.from(m)),
      ],
      sentGlossary: {
        for (final e in (_decodeMap(state['glossary'])).entries)
          e.key: '${e.value}',
      },
      batches: [
        for (final b in (state['batches'] as List? ?? const []))
          if (b is num) b.toInt(),
      ],
      contextTokens: (state['contextTokens'] as num?)?.toInt() ?? 0,
      contextReported: state['contextReported'] == true,
      lastCacheRead: (state['lastCacheRead'] as num?)?.toInt() ?? 0,
      droppedBatches: (state['droppedBatches'] as num?)?.toInt() ?? 0,
      pendingSeed: state['pendingSeed'] as String?,
    );
  }

  int id;
  final String bookId;
  final String model;
  final String provider;
  final int format;
  final List<mpa.ChatMessage> messages;

  /// Glossary entries already given in this conversation, by term, with a
  /// fingerprint of what was said so a changed entry is given again.
  final Map<String, String> sentGlossary;
  final List<int> batches;
  int contextTokens;

  /// Whether [contextTokens] is the provider's own count (else an
  /// estimate from the characters).
  bool contextReported;

  /// Tokens the last accepted request read from the prompt cache.
  int lastCacheRead;

  /// Batches pruned from this conversation so far.
  int droppedBatches;

  /// Earlier-book context to put before the first batch.
  String? pendingSeed;

  bool get isNew => messages.isEmpty;

  static String _fingerprint(GlossaryEntry e) =>
      '${e.preferredEnglish}|${e.notes ?? ''}';

  static String _key(GlossaryEntry e) =>
      e.term.isEmpty ? 'en:${e.preferredEnglish}' : e.term;

  List<GlossaryEntry> unsentGlossary(List<GlossaryEntry> relevant) => [
    for (final e in relevant)
      if (sentGlossary[_key(e)] != _fingerprint(e)) e,
  ];

  void markSent(List<GlossaryEntry> entries) {
    for (final e in entries) {
      sentGlossary[_key(e)] = _fingerprint(e);
    }
  }

  String encodeMessages() =>
      jsonEncode([for (final m in messages) m.toJson()]);

  String encodeState() => jsonEncode({
    'model': model,
    'provider': provider,
    'format': format,
    'glossary': sentGlossary,
    'batches': batches,
    'contextTokens': contextTokens,
    'contextReported': contextReported,
    'lastCacheRead': lastCacheRead,
    'droppedBatches': droppedBatches,
    if (pendingSeed != null) 'pendingSeed': pendingSeed,
  });

  static Map<String, dynamic> _decodeObject(String json) {
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } on FormatException {
      return {};
    }
  }

  static Map<String, dynamic> _decodeMap(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};
}
