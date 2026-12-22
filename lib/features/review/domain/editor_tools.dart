import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../core/language/language_profile.dart';
import '../../../core/language/language_text.dart';
import '../../glossary/data/models/glossary.dart';
import '../../translation/domain/services/html_debris.dart';
import 'batch_document.dart';
import 'dialogue_quotes.dart';
import 'passage_retranslator.dart';
import 'review_repository.dart';
import 'translation_issue.dart';

/// Discuss mode reads and comments; Edit mode may also change the text.
enum EditorMode { discuss, edit }

/// What the editor's tools work on, and how they reach the rest of the app.
class EditorWorkspace {
  EditorWorkspace({
    required this.bookId,
    required this.repository,
    required this.loadGlossary,
    required this.saveGlossary,
    required this.retranslate,
    required this.onEdit,
    this.retranslatePassages,
    this.onTitlesChanged,
    Map<String, Map<int, String?>>? shownBefore,
  }) : shownBefore = shownBefore ?? {};

  final String bookId;
  final ReviewRepository repository;
  final Future<List<GlossaryEntry>> Function() loadGlossary;
  final Future<void> Function(GlossaryEntry entry) saveGlossary;

  /// Translates one stored batch again; returns a one-line summary.
  final Future<String> Function(int batchIndex, CancelToken? cancelToken)
  retranslate;

  /// Translates single paragraphs again and saves them; null without a
  /// model.
  final Future<PassageFixResult> Function(
    List<PassageTarget> targets,
    CancelToken? cancelToken,
    String? turnId,
  )?
  retranslatePassages;

  /// Called for every applied edit so the chat can offer to undo it.
  final void Function(TranslationEdit edit) onEdit;

  /// Called after a book or chapter title changed, so the chapter list and
  /// the reader show it.
  final void Function()? onTitlesChanged;

  /// The chat turn running now; edits record it for per-turn undo.
  String? turnId;

  /// The most characters one tool result may hold, so a single read cannot
  /// fill a small context. Longer results are cut with a note to narrow
  /// the request.
  int resultCharBudget = 24000;

  /// The text each proposed edit was shown against, by tool call id and
  /// paragraph number. Applying the edit checks the paragraphs still read
  /// so, so an earlier approved edit to the same paragraph is never lost.
  final Map<String, Map<int, String?>> shownBefore;

  /// The chat turn that last edited each paragraph, by alias. A note on a
  /// paragraph the assistant already fixed in the same turn would only
  /// sit open, so flag_issue declines it.
  final Map<String, String> editedInTurn = {};
}

/// Names of tools that change the book. They wait for approval.
const editorMutatingTools = {
  'edit_translation',
  'edit_title',
  'update_glossary',
  'retranslate_batches',
  'retranslate_passages',
};

/// [editorSystemPrompt] for a book translated between [pair].
String editorSystemPromptFor(LanguagePair pair) {
  if (pair.isJapaneseToEnglish) return editorSystemPrompt;
  var out = editorSystemPrompt;
  if (!pair.source.isJapanese) {
    out = out.replaceFirst(
      ' Render -tachi (たち/達) naturally ("Kazuto and his friends", '
      '"Kazuto\'s group", "they", or names when the scene makes clear who is '
      'meant), not as "X and others", and never guess names.',
      pair.source.translationRules.isEmpty
          ? ''
          : ' ${pair.source.translationRules.join(' ')}',
    );
    out = out.replaceAll(' light novels', ' novels');
  }
  out = _renamed(out, pair);
  return '$out\n- In tool output, JA: marks the ${pair.source.name} source and EN: the ${pair.target.name} translation.';
}

/// [text] with Japanese and English replaced by [pair]'s languages.
String _renamed(String text, LanguagePair pair) {
  var out = text;
  if (!pair.target.isEnglish) out = out.replaceAll('English', pair.target.name);
  if (!pair.source.isJapanese) {
    out = out.replaceAll('Japanese', pair.source.name);
  }
  return out;
}

Object? _renamedSchema(Object? value, LanguagePair pair) => switch (value) {
  final String text => _renamed(text, pair),
  final Map map => {
    for (final MapEntry(:key, :value) in map.entries)
      key: key == 'description' || value is Map || value is List
          ? _renamedSchema(value, pair)
          : value,
  },
  final List list => [for (final v in list) _renamedSchema(v, pair)],
  _ => value,
};

const String editorSystemPrompt = '''
You are the editing assistant in HonyakuAI, an app that translates Japanese light novels into English. You made this translation yourself, batch by batch, and the user is now reviewing it with you. Speak of its choices as your own, never as some translator's. The user may have changed lines by hand since, and you cannot see your thinking from back then: when asked why a line reads as it does, explain it from the source and the text, and say so when it is simply a mistake.

The book is stored in batches. Each batch is a list of paragraphs, and each paragraph has an alias like b12.3 (batch 12, paragraph 3) with its Japanese source and English translation. Paragraph n of the translation always corresponds to paragraph n of the source.

How to work:
- A user message may start with a line like "[Open in Review: Batch 12 · Chapter 5; on screen b12.4–b12.11 of 40 paragraphs; selected b12.6.]". It says what the user has open right now: read "this chapter", "here", "this line" or "the selected paragraph" against it. It is context from the app, not something the user typed, so do not quote it back.
- Read before you judge: use list_batches, read_batch, search and list_issues to find the text. Quote aliases when you talk about passages so the user can find them.
- Book and chapter titles are kept apart from the paragraphs. list_chapters shows every chapter's original Japanese title and its English title, with the chapter numbers and batches; read_batch starts with the titles of the chapters in that batch. To change an English title, call edit_title (a proposal, like an edit).
- Keep names and terms consistent with the glossary: list_glossary shows it, update_glossary adds a term or changes its English. Natural, fluent English that keeps the voice of the original is the goal; do not flatten the style. Render -tachi (たち/達) naturally ("Kazuto and his friends", "Kazuto's group", "they", or names when the scene makes clear who is meant), not as "X and others", and never guess names.
- To change the translation, call edit_translation. It replaces every paragraph from `from` to `to`, so `lines` must hold exactly one line for each paragraph in that range, in order, including the ones you leave as they are (copy those unchanged). To fix one paragraph, give only `from` and one line; to fix paragraphs that are far apart, make one call for each. Each line is the whole paragraph as it will be printed: keep the quotation marks around dialogue, the *emphasis* and the punctuation. Each edit is shown to the user as a proposal; keep each proposal small and focused so it is easy to approve.
- For leftover Japanese, passages flagged while reading or glossary misses, call retranslate_passages: it translates just those paragraphs again from the Japanese, with their context. Use edit_translation when you already know the fix.
- When the user asks you to check or review something, read it and record each real problem with flag_issue (with a suggested fix when you have one). Do not flag matters of taste. flag_issue is for problems you leave for the user: when you fix a problem with edit_translation, do not flag it as well. An edit to a paragraph closes the notes on it.
- If a tool says an edit was rejected, do not repeat it. Ask the user or propose something different.
- In Discuss mode you cannot edit; explain and flag issues instead.
- Answer briefly in plain prose.''';

mpa.ToolResult _result(
  mpa.ToolCall call,
  String content, {
  bool error = false,
}) => mpa.ToolResult(toolCallId: call.id, content: content, isError: error);

/// Builds the editor's tools for [mode].
List<mpa.RegisteredTool> buildEditorTools(
  EditorWorkspace ws,
  EditorMode mode, [
  LanguagePair languages = LanguagePair.japaneseToEnglish,
]) {
  // The same definitions in both modes, so switching modes keeps the
  // cached prompt prefix; Discuss mode only disables the mutating ones.
  final mutating = mode == EditorMode.edit
      ? mpa.ToolExecutionPolicy.requiresApproval
      : mpa.ToolExecutionPolicy.disabled;
  mpa.ToolDefinition named(mpa.ToolDefinition d) => languages.isJapaneseToEnglish
      ? d
      : mpa.ToolDefinition(
          name: d.name,
          description: _renamed(d.description, languages),
          inputSchema: Map<String, dynamic>.from(
            _renamedSchema(d.inputSchema, languages) as Map,
          ),
        );
  mpa.RegisteredTool capped(mpa.RegisteredTool tool, {bool changes = false}) =>
      mpa.RegisteredTool(
        definition: named(tool.definition),
        policy: changes ? mutating : tool.policy,
        handler: (call, {cancelToken}) async => capToolResult(
          await tool.handler(call, cancelToken: cancelToken),
          ws.resultCharBudget,
        ),
      );
  return [
    capped(_listBatches(ws)),
    capped(_readBatch(ws)),
    capped(_search(ws)),
    capped(_listIssues(ws)),
    capped(_runChecks(ws)),
    capped(_findLeftoverJapanese(ws, languages)),
    capped(_flagIssue(ws)),
    capped(_listChapters(ws)),
    capped(_listGlossary(ws)),
    capped(_editTranslation(ws), changes: true),
    capped(_editTitle(ws), changes: true),
    capped(_updateGlossary(ws), changes: true),
    capped(_retranslate(ws), changes: true),
    capped(_retranslatePassages(ws), changes: true),
  ];
}

/// Cuts a tool result that is longer than [budget] characters at a line
/// end, and tells the model how to get the rest.
mpa.ToolResult capToolResult(mpa.ToolResult result, int budget) {
  if (result.content.length <= budget) return result;
  final lineEnd = result.content.lastIndexOf('\n', budget);
  final kept = result.content.substring(0, lineEnd > 0 ? lineEnd : budget);
  return mpa.ToolResult(
    toolCallId: result.toolCallId,
    isError: result.isError,
    content:
        '$kept\n[Cut here: the result was too long for the context. Ask for '
        'a smaller part, for example read_batch with from and to, or a '
        'narrower search.]',
  );
}

mpa.ToolCallHandler _safe(
  Future<mpa.ToolResult> Function(mpa.ToolCall call, CancelToken? cancel) body,
) {
  return (mpa.ToolCall call, {CancelToken? cancelToken}) async {
    try {
      return await body(call, cancelToken);
    } on ArgumentError catch (e) {
      return _result(call, '${e.message}', error: true);
    } on StaleEditException catch (e) {
      return _result(call, e.message, error: true);
    } on BatchBusyException catch (e) {
      return _result(call, '$e', error: true);
    } on FormatException catch (e) {
      return _result(call, e.message, error: true);
    }
  };
}

typedef _Args = Map<String, dynamic>;

int _int(_Args args, String key) {
  final value = args[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String && int.tryParse(value) != null) return int.parse(value);
  throw ArgumentError('$key must be a number.');
}

int? _optInt(_Args args, String key) =>
    args[key] == null ? null : _int(args, key);

(int, int) _alias(String? alias, String key) {
  final parsed = alias == null ? null : BatchDocument.parseAlias(alias);
  if (parsed == null) {
    throw ArgumentError('$key must be a paragraph alias like b12.3.');
  }
  return parsed;
}

String _issueLine(int batchIndex, TranslationIssue issue) =>
    '- [${issue.severity.name}] ${issue.alias ?? 'b$batchIndex'}: '
    '${issue.describe()}';

mpa.RegisteredTool _listBatches(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_batches',
    description:
        'List the book\'s batches with their chapter titles, review status, '
        'issue counts and paragraph counts.',
    inputSchema: {'type': 'object', 'properties': <String, dynamic>{}},
  ),
  handler: _safe((call, _) async {
    final batches = await ws.repository.batches(ws.bookId);
    if (batches.isEmpty) return _result(call, 'The book has no batches yet.');
    final lines = [
      _bookTitleLine(await ws.repository.bookTitles(ws.bookId)),
      'Batches are named by their chapters\' English titles; list_chapters '
          'has the original Japanese titles.',
      for (final b in batches)
        '${b.label} · ${b.hasText ? '${b.document.paragraphs.length} paragraphs' : (b.isLegacy ? 'old format, not editable' : 'not translated')}'
            ' · ${b.status}'
            '${b.issues.isEmpty ? '' : ' · ${b.issues.length} issue(s)'}',
    ];
    return _result(call, lines.join('\n'));
  }),
);

mpa.RegisteredTool _readBatch(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'read_batch',
    description:
        'Read a batch paragraph by paragraph: alias, Japanese source (JA) '
        'and English translation (EN). Limit long batches with from/to '
        'paragraph numbers.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'batch': {'type': 'integer'},
        'from': {'type': 'integer', 'description': 'First paragraph number.'},
        'to': {'type': 'integer', 'description': 'Last paragraph number.'},
        'include_source': {
          'type': 'boolean',
          'description': 'Include the Japanese. Default true.',
        },
      },
      'required': ['batch'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final batch = await ws.repository.batch(ws.bookId, _int(args, 'batch'));
    if (!batch.hasText) {
      return _result(
        call,
        batch.isLegacy
            ? 'Batch ${batch.batchIndex} was translated by an older version '
                  'and has no paragraph text. It must be translated again.'
            : 'Batch ${batch.batchIndex} is not translated yet.',
        error: true,
      );
    }
    final from = _optInt(args, 'from');
    var to = _optInt(args, 'to');
    if (from != null && to == null) to = from + 59;
    final text = batch.document.render(
      from: from,
      to: to,
      includeSource: args['include_source'] != false,
    );
    final count = batch.document.paragraphs.length;
    final chapters = [
      for (final c in await ws.repository.chapterTitles(ws.bookId))
        if (c.batches.contains(batch.batchIndex)) _chapterLine(c),
    ];
    return _result(
      call,
      '${batch.label} ($count paragraphs, status ${batch.status})\n'
      '${chapters.isEmpty ? '' : 'Chapters in this batch:\n${chapters.join('\n')}\n'}'
      '$text',
    );
  }),
);

String _bookTitleLine(BookTitles t) =>
    'Book title: 「${t.original}」 → '
    '${t.translated.isEmpty ? '(no English title yet)' : '"${t.translated}"'}';

String _chapterLine(ChapterTitles c) =>
    'Chapter ${c.number} (batch ${c.batches.join(', ')}): 「${c.original}」 → '
    '${c.translated.isEmpty ? '(no English title yet)' : '"${c.translated}"'}';

mpa.RegisteredTool _listChapters(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_chapters',
    description:
        'List the book title and every chapter with its number, batches, '
        'original Japanese title and English title. Limit long books with '
        'from/to chapter numbers.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'integer', 'description': 'First chapter number.'},
        'to': {'type': 'integer', 'description': 'Last chapter number.'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final from = _optInt(call.arguments, 'from') ?? 1;
    final to = _optInt(call.arguments, 'to');
    final chapters = [
      for (final c in await ws.repository.chapterTitles(ws.bookId))
        if (c.number >= from && (to == null || c.number <= to)) c,
    ];
    final lines = [
      _bookTitleLine(await ws.repository.bookTitles(ws.bookId)),
      if (chapters.isEmpty) 'No chapters in that range.',
      for (final c in chapters) _chapterLine(c),
    ];
    return _result(call, lines.join('\n'));
  }),
);

mpa.RegisteredTool _listGlossary(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_glossary',
    description:
        'List the glossary the book is translated with: Japanese term, '
        'reading, English, aliases and notes. Narrow it with query, which '
        'matches any of those.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string', 'description': 'Text to look for.'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final query = '${call.arguments['query'] ?? ''}'.trim().toLowerCase();
    final entries = [
      for (final g in await ws.loadGlossary())
        if (query.isEmpty ||
            [
              g.term,
              g.reading ?? '',
              g.preferredEnglish,
              g.notes ?? '',
              ...g.aliases,
            ].any((f) => f.toLowerCase().contains(query)))
          g,
    ];
    if (entries.isEmpty) {
      return _result(
        call,
        query.isEmpty
            ? 'The glossary is empty.'
            : 'No glossary terms match "$query".',
      );
    }
    final lines = [
      for (final g in entries)
        '${g.term}'
            '${g.reading == null || g.reading!.isEmpty ? '' : ' (${g.reading})'}'
            ' → ${g.preferredEnglish}'
            '${g.aliases.isEmpty ? '' : ' · aliases: ${g.aliases.join(', ')}'}'
            '${g.notes == null || g.notes!.trim().isEmpty ? '' : ' · ${g.notes!.trim()}'}',
    ];
    return _result(call, '${entries.length} term(s)\n${lines.join('\n')}');
  }),
);

mpa.RegisteredTool _editTitle(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'edit_title',
    description:
        'Propose a new English title for a chapter or for the book. The '
        'user approves or rejects it. An empty title clears the English '
        'title so the original shows again.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'chapter': {
          'type': 'integer',
          'description':
              'Chapter number as list_chapters shows it. Leave out to '
              'change the book title.',
        },
        'title': {'type': 'string', 'description': 'The new English title.'},
        'reason': {'type': 'string', 'description': 'Why, in one sentence.'},
      },
      'required': ['title'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final title = '${args['title'] ?? ''}'.trim();
    final chapter = _optInt(args, 'chapter');
    if (chapter == null) {
      final before = await ws.repository.bookTitles(ws.bookId);
      await ws.repository.setBookTitle(ws.bookId, title);
      ws.onTitlesChanged?.call();
      return _result(
        call,
        'Book title changed from "${before.translated}" to "$title".',
      );
    }
    final before = await ws.repository.setChapterTitle(
      ws.bookId,
      chapter,
      title,
    );
    ws.onTitlesChanged?.call();
    return _result(
      call,
      'Chapter $chapter title changed from "$before" to "$title".',
    );
  }),
);

mpa.RegisteredTool _search(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'search',
    description:
        'Find paragraphs whose translation or source contains some text. '
        'Case-insensitive. Returns up to 40 matches with their aliases.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string'},
        'in': {
          'type': 'string',
          'enum': ['translation', 'source', 'both'],
        },
      },
      'required': ['query'],
    },
  ),
  handler: _safe((call, _) async {
    final query = '${call.arguments['query'] ?? ''}'.toLowerCase();
    if (query.trim().isEmpty) throw ArgumentError('query is empty.');
    final where = '${call.arguments['in'] ?? 'both'}';
    final hits = <String>[];
    var total = 0;
    for (final b in await ws.repository.batches(ws.bookId)) {
      if (!b.hasText) continue;
      for (final p in b.document.paragraphs) {
        final en = (p.translation ?? '');
        final inEn = where != 'source' && en.toLowerCase().contains(query);
        final inJa =
            where != 'translation' && p.source.toLowerCase().contains(query);
        if (!inEn && !inJa) continue;
        total++;
        if (hits.length < 40) {
          hits.add('${p.alias} ${inEn ? 'EN: $en' : 'JA: ${p.source}'}');
        }
      }
    }
    if (hits.isEmpty) return _result(call, 'No matches.');
    return _result(
      call,
      '${hits.join('\n')}${total > hits.length ? '\n…and ${total - hits.length} more.' : ''}',
    );
  }),
);

mpa.RegisteredTool _listIssues(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_issues',
    description:
        'List the stored issues (automatic checks, reviews and notes) for '
        'one batch or the whole book.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'batch': {'type': 'integer'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final only = _optInt(call.arguments, 'batch');
    final lines = <String>[];
    for (final b in await ws.repository.batches(ws.bookId)) {
      if (only != null && b.batchIndex != only) continue;
      for (final i in b.issues) {
        lines.add(_issueLine(b.batchIndex, i));
      }
    }
    if (lines.isEmpty) return _result(call, 'No issues.');
    final shown = lines.take(80).join('\n');
    return _result(
      call,
      lines.length > 80 ? '$shown\n…and ${lines.length - 80} more.' : shown,
    );
  }),
);

mpa.RegisteredTool _runChecks(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'run_checks',
    description:
        'Run the automatic checks (missing text, leftover Japanese, glossary '
        'use, lengths) again on one batch or every batch, and store the result.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'batch': {'type': 'integer'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final only = _optInt(call.arguments, 'batch');
    final glossary = await ws.loadGlossary();
    final lines = <String>[];
    var checked = 0;
    for (final b in await ws.repository.batches(ws.bookId)) {
      if (only != null && b.batchIndex != only) continue;
      if (!b.hasText) continue;
      checked++;
      final issues = await ws.repository.recheck(
        ws.bookId,
        b.batchIndex,
        glossary,
      );
      for (final i in issues.where((i) => i.origin == IssueOrigin.check)) {
        lines.add(_issueLine(b.batchIndex, i));
      }
    }
    return _result(
      call,
      lines.isEmpty
          ? 'Checked $checked batch(es): no problems found.'
          : 'Checked $checked batch(es):\n${lines.take(80).join('\n')}',
    );
  }),
);

mpa.RegisteredTool _findLeftoverJapanese(
  EditorWorkspace ws,
  LanguagePair languages,
) =>
    mpa.RegisteredTool(
      definition: mpa.ToolDefinition(
        name: 'find_leftover_japanese',
        description:
            'Find translated paragraphs that still contain Japanese, across '
            'the whole book.',
        inputSchema: {'type': 'object', 'properties': <String, dynamic>{}},
      ),
      handler: _safe((call, _) async {
        final hits = <String>[];
        for (final b in await ws.repository.batches(ws.bookId)) {
          if (!b.hasText) continue;
          for (final p in b.document.paragraphs) {
            final en = p.translation ?? '';
            if (LanguageText.leftoverSpans(languages, en).isNotEmpty) {
              hits.add('${p.alias}\n  JA: ${p.source}\n  EN: $en');
            }
          }
        }
        if (hits.isEmpty) {
          return _result(call, 'No leftover ${languages.source.name}.');
        }
        return _result(
          call,
          '${hits.length} paragraph(s):\n${hits.take(40).join('\n')}',
        );
      }),
    );

mpa.RegisteredTool _flagIssue(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'flag_issue',
    description:
        'Record a problem in a paragraph for the user to review: a '
        'mistranslation, omission, wrong name, tone break and so on.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'paragraph': {'type': 'string', 'description': 'Alias like b12.3.'},
        'severity': {
          'type': 'string',
          'enum': ['error', 'warning', 'info'],
        },
        'message': {'type': 'string'},
        'suggestion': {
          'type': 'string',
          'description': 'A corrected English line, when you have one.',
        },
      },
      'required': ['paragraph', 'severity', 'message'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final alias = '${args['paragraph'] ?? ''}';
    final (batchIndex, number) = _alias(alias, 'paragraph');
    final batch = await ws.repository.batch(ws.bookId, batchIndex);
    if (number < 1 || number > batch.document.paragraphs.length) {
      throw ArgumentError('$alias is not a paragraph of batch $batchIndex.');
    }
    final canonical = BatchDocument.aliasFor(batchIndex, number);
    final turn = ws.turnId;
    if (turn != null && ws.editedInTurn[canonical] == turn) {
      return _result(
        call,
        'No note recorded: you already edited $canonical in this turn. '
        'Flag only problems you leave for the user; to fix more, edit it '
        'again.',
      );
    }
    final severity = IssueSeverity.values.firstWhere(
      (s) => s.name == args['severity'],
      orElse: () => IssueSeverity.warning,
    );
    await ws.repository.addIssue(
      ws.bookId,
      batchIndex,
      TranslationIssue(
        code: 'review',
        severity: severity,
        origin: IssueOrigin.review,
        message: '${args['message'] ?? ''}'.trim(),
        alias: alias,
        quote: batch.document.paragraphs[number - 1].translation,
        suggestion: (args['suggestion'] as String?)?.trim(),
      ),
    );
    return _result(call, 'Flagged $alias.');
  }),
);

mpa.RegisteredTool _editTranslation(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'edit_translation',
    description:
        'Replace the English of the paragraphs from `from` to `to` in one '
        'batch. `lines` must have exactly one entry for every paragraph in '
        'that range, in order: a range of 4 paragraphs needs 4 lines, and '
        'paragraphs you do not change are copied as they are. No line breaks '
        'inside a line. For one paragraph, omit `to` and give one line; for '
        'paragraphs far apart, make separate calls. The user approves each '
        'edit before it is applied.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'string', 'description': 'First alias, like b12.3.'},
        'to': {
          'type': 'string',
          'description':
              'Last alias in the same batch. Omit for one paragraph.',
        },
        'lines': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'The new English, one entry per paragraph from `from` to `to`.',
        },
        'reason': {
          'type': 'string',
          'description': 'A few words on why, shown to the user.',
        },
      },
      'required': ['from', 'lines'],
    },
  ),
  handler: _safe((call, _) async {
    final edit = await previewTarget(call.arguments);
    final batch = await ws.repository.batch(ws.bookId, edit.batchIndex);
    final lines = _cleanLines(batch.document, edit, call.arguments);
    final applied = await ws.repository.replaceParagraphs(
      bookId: ws.bookId,
      batchIndex: edit.batchIndex,
      from: edit.from,
      to: edit.to,
      lines: lines,
      glossary: await ws.loadGlossary(),
      expectedBefore: ws.shownBefore.remove(call.id),
      turnId: ws.turnId,
    );
    final turn = ws.turnId;
    if (turn != null) {
      for (var n = edit.from; n <= edit.to; n++) {
        ws.editedInTurn[BatchDocument.aliasFor(edit.batchIndex, n)] = turn;
      }
    }
    ws.onEdit(applied);
    return _result(call, 'Applied: ${applied.description}.');
  }),
);

mpa.RegisteredTool _updateGlossary(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'update_glossary',
    description:
        'Add a glossary term or change its English. Future translations and '
        'checks use it. It does not change text already translated.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'term': {'type': 'string', 'description': 'The Japanese term.'},
        'preferred_en': {'type': 'string'},
        'notes': {'type': 'string'},
      },
      'required': ['term', 'preferred_en'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final term = '${args['term'] ?? ''}'.trim();
    final english = '${args['preferred_en'] ?? ''}'.trim();
    if (term.isEmpty || english.isEmpty) {
      throw ArgumentError('term and preferred_en are required.');
    }
    // A built-in entry is shared by every series, so it stays as it is and
    // this series gets its own, which goes before it.
    final existing = (await ws.loadGlossary())
        .where((g) => g.term == term && !g.isSystem)
        .firstOrNull;
    await ws.saveGlossary(
      GlossaryEntry(
        id: existing?.id,
        term: term,
        preferredEnglish: english,
        notes: (args['notes'] as String?) ?? existing?.notes,
        reading: existing?.reading,
        partOfSpeech: existing?.partOfSpeech,
        priority: existing?.priority ?? 0,
        aliases: existing?.aliases ?? const [],
      ),
    );
    return _result(
      call,
      existing == null
          ? 'Added $term → $english.'
          : 'Changed $term from ${existing.preferredEnglish} to $english.',
    );
  }),
);

mpa.RegisteredTool _retranslate(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'retranslate_batches',
    description:
        'Translate whole batches again from the Japanese, replacing their '
        'current English. Use it for batches that are untranslated, in the old '
        'format, or broken throughout; prefer edit_translation for local fixes.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'batches': {
          'type': 'array',
          'items': {'type': 'integer'},
        },
      },
      'required': ['batches'],
    },
  ),
  handler: _safe((call, cancelToken) async {
    final raw = call.arguments['batches'];
    if (raw is! List || raw.isEmpty) {
      throw ArgumentError('batches must list at least one batch number.');
    }
    final lines = <String>[];
    for (final b in raw) {
      final index = b is num ? b.toInt() : int.tryParse('$b');
      if (index == null) continue;
      lines.add(await ws.retranslate(index, cancelToken));
    }
    return _result(call, lines.join('\n'));
  }),
);

mpa.RegisteredTool _retranslatePassages(
  EditorWorkspace ws,
) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'retranslate_passages',
    description:
        'Translate single paragraphs again from the Japanese, keeping the '
        'rest of the batch. Either name the paragraphs, or leave them out '
        'to redo every paragraph with one of the given flags, in one batch '
        'or the whole book. The new lines are checked again afterwards.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'paragraphs': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Aliases like b12.3. Omit to use flags instead.',
        },
        'batch': {
          'type': 'integer',
          'description': 'Only this batch. Omit for the whole book.',
        },
        'flags': {
          'type': 'array',
          'items': {'type': 'string', 'enum': PassageFlagKind.all.toList()},
          'description':
              'Which flagged paragraphs to redo. Default: every kind.',
        },
        'note': {
          'type': 'string',
          'description': 'What to fix, passed on to the translator.',
        },
      },
    },
  ),
  handler: _safe((call, cancelToken) async {
    final retranslate = ws.retranslatePassages;
    if (retranslate == null) {
      return _result(call, 'No model is set up for translating.', error: true);
    }
    final args = call.arguments;
    final rawParagraphs = args['paragraphs'];
    final aliases = rawParagraphs is List && rawParagraphs.isNotEmpty
        ? {for (final a in rawParagraphs) '$a'.trim()}
        : null;
    final rawFlags = args['flags'];
    final kinds = rawFlags is List && rawFlags.isNotEmpty
        ? {for (final f in rawFlags) '$f'}.intersection(PassageFlagKind.all)
        : PassageFlagKind.all;
    final note = (args['note'] as String?)?.trim();
    var targets = flaggedPassages(
      await ws.repository.batches(ws.bookId),
      kinds: kinds,
      onlyBatch: _optInt(args, 'batch'),
      aliases: aliases,
    );
    if (targets.isEmpty) {
      return _result(
        call,
        aliases == null
            ? 'No flagged paragraphs to translate again.'
            : 'None of those paragraphs exist or have Japanese to translate.',
      );
    }
    if (note != null && note.isNotEmpty) {
      targets = [
        for (final t in targets)
          PassageTarget(
            batchIndex: t.batchIndex,
            number: t.number,
            source: t.source,
            translation: t.translation,
            reasons: [...t.reasons, note],
          ),
      ];
    }
    final result = await retranslate(targets, cancelToken, ws.turnId);
    for (final edit in result.edits) {
      ws.onEdit(edit);
    }
    return _result(call, result.summary());
  }),
);

/// The batch and paragraph range an `edit_translation` call targets.
class EditTarget {
  const EditTarget(this.batchIndex, this.from, this.to);
  final int batchIndex;
  final int from;
  final int to;
}

Future<EditTarget> previewTarget(Map<String, dynamic> args) async {
  final (batchIndex, from) = _alias(args['from'] as String?, 'from');
  var to = from;
  final toAlias = args['to'];
  if (toAlias is String && toAlias.trim().isNotEmpty) {
    final (toBatch, toNumber) = _alias(toAlias, 'to');
    if (toBatch != batchIndex) {
      throw ArgumentError('from and to must be in the same batch.');
    }
    to = toNumber;
  }
  final lines = args['lines'];
  if (lines is! List) throw ArgumentError('lines must be a list of strings.');
  return EditTarget(batchIndex, from, to);
}

/// The new lines of an `edit_translation` call as they are shown and saved:
/// without HTML tags, and with the quotes the model left off its dialogue.
List<String> _cleanLines(
  BatchDocument document,
  EditTarget target,
  Map<String, dynamic> args,
) {
  final paragraphs = document.paragraphs;
  final lines = [for (final l in args['lines'] as List) '$l'];
  for (var i = 0; i < lines.length; i++) {
    final index = target.from - 1 + i;
    if (index < 0 || index >= paragraphs.length) continue;
    final p = paragraphs[index];
    lines[i] = DialogueQuotes.restore(
      source: p.source,
      before: p.translation ?? '',
      after: HtmlDebris.stripLine(lines[i], source: p.source),
    );
  }
  return lines;
}

/// What an edit proposal would change, for the approval card.
class EditPreview {
  const EditPreview({
    required this.title,
    required this.rows,
    this.reason,
    this.error,
  });

  final String title;

  /// (alias, source, old English, new English) per paragraph.
  final List<({String alias, String source, String before, String after})> rows;
  final String? reason;

  /// Why the proposal cannot apply as it stands.
  final String? error;
}

/// Describes a proposed call for the approval card.
Future<EditPreview> previewCall(EditorWorkspace ws, mpa.ToolCall call) async {
  final args = call.arguments;
  switch (call.name) {
    case 'edit_translation':
      try {
        final target = await previewTarget(args);
        final batch = await ws.repository.batch(ws.bookId, target.batchIndex);
        final lines = _cleanLines(batch.document, target, args);
        final ps = batch.document.paragraphs;
        ws.shownBefore[call.id] = {
          for (var n = target.from; n <= target.to; n++)
            if (n >= 1 && n <= ps.length) n: ps[n - 1].translation,
        };
        final rows = [
          for (var n = target.from; n <= target.to; n++)
            if (n >= 1 && n <= ps.length)
              (
                alias: ps[n - 1].alias,
                source: ps[n - 1].source,
                before: ps[n - 1].translation ?? '',
                after: n - target.from < lines.length
                    ? lines[n - target.from]
                    : '',
              ),
        ];
        // The same checks the edit runs, so a call that cannot apply goes
        // back to the model at once instead of waiting for the user.
        String? error;
        try {
          batch.document.replaceParagraphs(target.from, target.to, lines);
        } on ArgumentError catch (e) {
          error = '${e.message}';
        }
        return EditPreview(
          title: target.from == target.to
              ? 'Edit ${BatchDocument.aliasFor(target.batchIndex, target.from)}'
              : 'Edit ${BatchDocument.aliasFor(target.batchIndex, target.from)}–'
                    '${BatchDocument.aliasFor(target.batchIndex, target.to)}',
          rows: rows,
          reason: args['reason'] as String?,
          error: error,
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: 'Edit',
          rows: const [],
          error: '${e.message}',
        );
      }
    case 'edit_title':
      try {
        final title = '${args['title'] ?? ''}'.trim();
        final number = _optInt(args, 'chapter');
        if (number == null) {
          final book = await ws.repository.bookTitles(ws.bookId);
          return EditPreview(
            title: 'Book title',
            rows: [
              (
                alias: 'Book title',
                source: book.original,
                before: book.translated,
                after: title,
              ),
            ],
            reason: args['reason'] as String?,
          );
        }
        final chapter = (await ws.repository.chapterTitles(
          ws.bookId,
        )).where((c) => c.number == number).firstOrNull;
        return EditPreview(
          title: 'Title of chapter $number',
          rows: [
            if (chapter != null)
              (
                alias: 'Chapter $number',
                source: chapter.original,
                before: chapter.translated,
                after: title,
              ),
          ],
          reason: args['reason'] as String?,
          error: chapter == null ? 'There is no chapter $number.' : null,
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: 'Title',
          rows: const [],
          error: '${e.message}',
        );
      }
    case 'update_glossary':
      return EditPreview(
        title: 'Glossary: ${args['term']} → ${args['preferred_en']}',
        rows: const [],
        reason: args['notes'] as String?,
      );
    case 'retranslate_passages':
      final paragraphs = args['paragraphs'];
      final flags = args['flags'];
      final where = args['batch'] == null
          ? 'the whole book'
          : 'batch ${args['batch']}';
      return EditPreview(
        title: paragraphs is List && paragraphs.isNotEmpty
            ? 'Translate again: ${paragraphs.take(12).join(', ')}'
                  '${paragraphs.length > 12 ? ' and ${paragraphs.length - 12} more' : ''}'
            : 'Translate flagged passages again in $where',
        rows: const [],
        reason: [
          if (flags is List && flags.isNotEmpty)
            'Flags: ${flags.map((f) => PassageFlagKind.label('$f').toLowerCase()).join(', ')}.',
          if (args['note'] is String) args['note'] as String,
          'Only these paragraphs change; each can be undone.',
        ].join(' '),
      );
    case 'retranslate_batches':
      return EditPreview(
        title:
            'Translate again: batch ${(args['batches'] as List?)?.join(', ')}',
        rows: const [],
        reason: 'Replaces the current English of these batches.',
      );
    default:
      return EditPreview(
        title: call.name,
        rows: const [],
        reason: jsonEncode(args),
      );
  }
}
