import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../core/database/daos/paragraphs_dao.dart';
import '../../../core/database/daos/summaries_dao.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/language/language_text.dart';
import '../../../core/text/furigana.dart';
import '../../glossary/data/models/glossary.dart';
import '../../paragraphs/data/chapter_texts.dart';
import '../../paragraphs/data/paragraph_search.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../summaries/domain/summary_text.dart';
import '../../translation/domain/services/constants.dart';
import '../../translation/domain/services/html_debris.dart';
import 'dialogue_quotes.dart';
import 'editor_tasks.dart';
import 'paragraph_join.dart';
import 'passage_retranslator.dart';
import 'review_repository.dart';
import 'text_replacement.dart';
import 'translation_issue.dart';
import 'translation_shift.dart';
import 'translation_stance.dart';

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
    this.onTasks,
    this.summariesBefore,
    this.readersPlace,
    Map<String, Map<int, String?>>? shownBefore,
  }) : shownBefore = shownBefore ?? {};

  final String bookId;
  final ReviewRepository repository;
  final Future<List<GlossaryEntry>> Function() loadGlossary;
  final Future<void> Function(GlossaryEntry entry) saveGlossary;

  /// Translates a chapter, all of it anew or with `onlyMissing` what is
  /// not translated yet; returns a one-line summary.
  final Future<String> Function(
    int chapterIndex,
    CancelToken? cancelToken,
    String? turnId, {
    bool onlyMissing,
  })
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

  /// Takes the assistant's task list, whole, each time it changes it.
  final void Function(EditorTaskList tasks)? onTasks;

  /// Where the summaries the model may read end, and what a search lists by
  /// itself, so a reader isn't told what comes later; null for all of them.
  final ({int chapterIndex, int number})? summariesBefore;

  /// Where the user is in the book, for a search to start from: what they
  /// have open in Review, or else the chapter they are reading.
  final Future<UserPlace?> Function()? readersPlace;

  /// The chat turn running now; edits record it for per-turn undo.
  String? turnId;

  /// The most characters one tool result may hold, so a single read cannot
  /// fill a small context. Longer results are cut with a note to narrow
  /// the request.
  int resultCharBudget = 24000;

  /// The text each proposed edit was shown against, by tool call id and
  /// paragraph number (for `replace_text`, which reaches over chapters, the
  /// paragraph's row id). Applying the edit checks the paragraphs still read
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
  'replace_text',
  'edit_summary',
  'edit_title',
  'update_glossary',
  'shift_translations',
  'join_or_split',
  'retranslate_chapters',
  'retranslate_passages',
};

/// [editorSystemPrompt] for a book translated between [pair].
String editorSystemPromptFor(LanguagePair pair) {
  var out = editorSystemPrompt;
  if (pair.source.isJapanese && pair.dropsHonorifics) {
    out = '$out\n- ${pair.source.dropHonorificsRule}';
  }
  if (pair.isJapaneseToEnglish) return out;
  if (!pair.source.isJapanese) {
    out = out.replaceFirst('$_omittedSubjectsRule\n', '');
    out = out.replaceFirst(
      ' Render -tachi (たち/達) naturally ("Kazuto and his friends", '
      '"Kazuto\'s group", "they", or names when the scene makes clear who is '
      'meant), not as "X and others", and never guess names.',
      pair.translationRules.isEmpty
          ? ''
          : ' ${pair.translationRules.join(' ')}',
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

/// For Japanese only: other languages name who acts, or omit it otherwise.
const _omittedSubjectsRule =
    '- Japanese leaves out who does what. Work it out from the clues: who speaks to whom and how, giving and receiving verbs (あげる, くれる, もらう), honorifics, the lines around it, and what the summaries say about who owes, promised or knows what. When the clues don\'t settle it, say so instead of guessing.';

const String editorSystemPrompt =
    '''
You are the editing assistant in HonyakuAI, an app that translates Japanese light novels into English. The user is reviewing the translation with you. $translationStance You cannot see what the translator was thinking: when asked why a line reads as it does, explain it from the source and the text, and say so when it is simply a mistake.

The book is stored by chapter. Each chapter is a list of paragraphs, and each paragraph has an alias like c12.3 (chapter 12, paragraph 3) with its Japanese source and English translation. Numbers follow the lines of the original: a number that is missing belongs to a line joined to the paragraph before it. In the source, {野中|のなか} is a word with the reading the author printed over it, and {{IMG:2}} is a picture, which stays as it is in the translation.

How to work:
- A user message may start with a line like "[Open in Review: Chapter 12 · The Festival; on screen c12.4–c12.11 of 40 paragraphs; selected c12.6.]". It says what the user has open right now: read "this chapter", "here", "this line" or "the selected paragraph" against it. It is context from the app, not something the user typed, so do not quote it back.
- Read before you judge: use list_chapters, read_chapter, search and list_issues to find the text. Quote aliases when you talk about passages so the user can find them.
- Book and chapter titles are kept apart from the paragraphs. list_chapters shows every chapter's number, original Japanese title and English title, and how much of it is translated; read_chapter starts with the chapter's titles. To change an English title, call edit_title (a proposal, like an edit). When the user asks what a title means or how good it is, look at the book's synopsis and tags (list_chapters shows them) and, for a chapter's, at the chapter, and offer two or three alternatives that differ in more than a word; propose one only once the user picks it or asks you to change it.
- When the user doubts a line, work it out again from the Japanese before you answer. When they suggest a reading, check it the same way: if it doesn't fit, say so plainly and why, and do not agree just to please them.
- Keep names and terms consistent with the glossary: list_glossary shows it, update_glossary adds a term or changes its English. Natural, fluent English that keeps the voice of the original is the goal; do not flatten the style. Render -tachi (たち/達) naturally ("Kazuto and his friends", "Kazuto's group", "they", or names when the scene makes clear who is meant), not as "X and others", and never guess names.
- Text often refers to something that happened long before: "that promise", "the man from back then". When the chapter doesn't show what is meant, call read_summaries: it lists what happened, each line with the paragraph it is about. Then read the paragraphs there with read_chapter before you decide or edit. A summary only shows where to look; it can be wrong, and its wording is never a source. Say which earlier passage you relied on.
$_omittedSubjectsRule
- When an edit makes a summary line wrong, above all who did what, give the corrected line in edit_translation's `summary`. When only the summary is wrong, call edit_summary. A line marked (may be outdated) was near a change made by hand: check it against the text before you rely on it, and set it right with edit_summary.
- To change the translation, call edit_translation. It replaces every paragraph from `from` to `to`, so `lines` must hold exactly one line for each paragraph in that range, in order, including the ones you leave as they are (copy those unchanged). To fix one paragraph, give only `from` and one line; to fix paragraphs that are far apart, make one call for each. Each line is the whole paragraph as it will be printed; only a paragraph that must be printed as two has a line break in it. Keep the quotation marks around dialogue, the *emphasis* and the punctuation. $bracketsRule Each edit is shown to the user as a proposal; keep each proposal small and focused so it is easy to approve.
- To change a word, name or phrase and nothing else, in one paragraph or in many, call replace_text instead of writing the paragraphs again. Search for it first, so you know what it will change: leave out with `except` the paragraphs where it means something else, and set right with edit_translation what no longer fits around it ("a" before a vowel, a verb form). It leaves titles and the glossary alone: for a name or term, call update_glossary as well, and edit_title where a title has it.
- For leftover Japanese, passages flagged while reading or glossary misses, call retranslate_passages: it translates just those paragraphs again from the Japanese, with their context. Use edit_translation when you already know the fix.
- When the English is off by one, each paragraph holding the translation of the one before or after it, call shift_translations instead of writing the lines again: the text and its notes move along the paragraphs. Then fix or retranslate the paragraph left empty.
- When the original breaks one sentence over two paragraphs, so that each holds half of it, call join_or_split to make them one, with the whole sentence translated anew instead of the two halves put together. It also takes apart a paragraph joined by mistake, back into the lines of the original. Don't join paragraphs only because they are short: the breaks are the author's.
- When the user asks you to check or review something, read it and record each real problem with flag_issue (with a suggested fix when you have one). Do not flag matters of taste. In a review of a chapter, check above all who does what to whom: read the summaries up to that chapter first, then follow in every scene who speaks, acts, gives and receives. Flag that only when you can name the clue in the original that contradicts the translation, and say what it is. flag_issue is for problems you leave for the user: when you fix a problem with edit_translation, do not flag it as well. An edit to a paragraph closes the notes on it.
- For a job of more than a few steps, such as going through several chapters, call update_tasks first with the steps, and again as each one is done. Put what you must remember in its notes: long chats lose their oldest text, and then the list is what you go on from. A message may start with "[Your task list for the job you are on: …]", put there by the app: go on from there when the user wants the job continued. A quick question needs no list.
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
  mpa.ToolDefinition named(mpa.ToolDefinition d) =>
      languages.isJapaneseToEnglish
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
    capped(_readChapter(ws, languages)),
    capped(_readSummaries(ws)),
    capped(_search(ws)),
    capped(_listIssues(ws)),
    capped(_runChecks(ws)),
    capped(_findLeftoverJapanese(ws, languages)),
    capped(_flagIssue(ws)),
    capped(_listChapters(ws)),
    capped(_listGlossary(ws)),
    capped(_updateTasks(ws)),
    capped(_editTranslation(ws), changes: true),
    capped(_replaceText(ws), changes: true),
    capped(_editSummary(ws), changes: true),
    capped(_shiftTranslations(ws), changes: true),
    capped(_joinOrSplit(ws), changes: true),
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
        'a smaller part, for example read_chapter with from and to, or a '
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
    } on ChapterBusyException catch (e) {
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

/// The chapter's index an argument names by its number, or null when it is
/// left out.
int? _optChapter(_Args args) => switch (_optInt(args, 'chapter')) {
  null => null,
  final number => number - 1,
};

({int chapterIndex, int number}) _alias(String? alias, String key) {
  final parsed = alias == null ? null : ChapterText.parseAlias(alias);
  if (parsed == null) {
    throw ArgumentError('$key must be a paragraph alias like c12.3.');
  }
  return parsed;
}

String _issueLine(int chapterIndex, TranslationIssue issue) =>
    '- [${issue.severity.name}] ${issue.alias ?? 'c${chapterIndex + 1}'}: '
    '${issue.describe()}';

mpa.RegisteredTool _readChapter(
  EditorWorkspace ws,
  LanguagePair languages,
) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'read_chapter',
    description:
        'Read the paragraphs `from` to `to` of a chapter: alias, Japanese '
        'source (JA) and English translation (EN). Read only the part you '
        'need; the whole chapter only when the task is about all of it. '
        'list_chapters and every read say how many paragraphs a chapter has; '
        'a `to` past the end reads to the end.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'chapter': {'type': 'integer', 'description': 'Chapter number.'},
        'from': {'type': 'integer', 'description': 'First paragraph number.'},
        'to': {'type': 'integer', 'description': 'Last paragraph number.'},
        'include_source': {
          'type': 'boolean',
          'description': 'Include the Japanese. Default true.',
        },
      },
      'required': ['chapter', 'from', 'to'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final chapter = await ws.repository.chapter(
      ws.bookId,
      _int(args, 'chapter') - 1,
    );
    final from = _int(args, 'from');
    final to = _int(args, 'to');
    final last = chapter.document.paragraphs.lastOrNull?.lastNumber;
    if (last != null && (from > last || to < from)) {
      throw ArgumentError(
        'Chapter ${chapter.number} has $last paragraphs: from $from to $to '
        'is not a part of it.',
      );
    }
    final text = chapter.document.render(
      from: from,
      to: to,
      includeSource: args['include_source'] != false,
    );
    final title = await ws.repository.chapterTitle(
      ws.bookId,
      chapter.chapterIndex,
    );
    final summary = [
      for (final line in _readable(
        ws,
        await ws.repository.summaryOf(chapter.document.chapterId),
      ))
        if (line.number >= from && line.number <= to) _summaryLine(line),
    ];
    return _result(
      call,
      [
        if (title != null) _chapterLine(title),
        'Review status: ${chapter.status}',
        if (summary.isNotEmpty ||
            (ws.summariesBefore == null && chapter.document.isTranslated))
          'Summary (${SummaryText.lengthOf(chapter.document.paragraphs, languages)} '
              'for the whole chapter)'
              '${summary.isEmpty ? ': none here' : ':\n${summary.join('\n')}'}',
        text,
      ].join('\n'),
    );
  }),
);

/// The summary lines the model may read.
Future<List<SummaryLine>> _summaries(EditorWorkspace ws) async =>
    _readable(ws, await ws.repository.summaries(ws.bookId));

/// Those of [lines] the model may read.
List<SummaryLine> _readable(EditorWorkspace ws, List<SummaryLine> lines) {
  final end = ws.summariesBefore;
  return [
    for (final line in lines)
      if (end == null ||
          line.chapterIndex < end.chapterIndex ||
          (line.chapterIndex == end.chapterIndex && line.number < end.number))
        line,
  ];
}

String _summaryLine(SummaryLine line) =>
    '- ${line.alias}${line.outdated ? ' (may be outdated)' : ''}: '
    '${line.text.replaceAll('\n', ' ')}';

/// "3, 5–9" for chapter numbers in order.
String _numberRanges(List<int> numbers) {
  final out = <String>[];
  for (var i = 0; i < numbers.length; i++) {
    final start = numbers[i];
    while (i + 1 < numbers.length && numbers[i + 1] == numbers[i] + 1) {
      i++;
    }
    out.add(start == numbers[i] ? '$start' : '$start–${numbers[i]}');
  }
  return out.join(', ');
}

mpa.RegisteredTool _readSummaries(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'read_summaries',
    description:
        'What happens in the book, a line for each event with the paragraph '
        'it is about. Use it to find where something earlier happened, then '
        'read that place. Give `to` as the chapter you are working on to '
        'leave out what comes later. When the book is too long for one '
        'answer, the last chapters asked for come first and the answer says '
        'how to get the ones before.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'integer', 'description': 'First chapter number.'},
        'to': {'type': 'integer', 'description': 'Last chapter number.'},
        'about': {
          'type': 'string',
          'description':
              'Only lines with this name or word, as the English has it.',
        },
      },
    },
  ),
  handler: _safe((call, _) async {
    final from = _optInt(call.arguments, 'from') ?? 1;
    final to = _optInt(call.arguments, 'to');
    final about = '${call.arguments['about'] ?? ''}'.trim().toLowerCase();
    bool asked(int chapterIndex) =>
        chapterIndex + 1 >= from && (to == null || chapterIndex + 1 <= to);
    final all = [
      for (final line in await _summaries(ws))
        if (asked(line.chapterIndex)) line,
    ];
    final lines = [
      for (final line in all)
        if (about.isEmpty || line.text.toLowerCase().contains(about)) line,
    ];
    final has = {for (final line in all) line.chapterIndex};
    final end = ws.summariesBefore;
    final without = [
      for (final c in await ws.repository.chapterTitles(ws.bookId))
        if (asked(c.chapterIndex) &&
            c.hasText &&
            !has.contains(c.chapterIndex) &&
            (end == null || c.chapterIndex < end.chapterIndex))
          c.chapterIndex + 1,
    ];

    // The nearest chapters matter most, so a long list loses its start.
    final notes = [
      if (without.isNotEmpty)
        'Translated chapters without a summary: ${_numberRanges(without)}. '
            'Use search or read_chapter there. The user can make the missing '
            'summaries in Book settings.',
    ];
    final room =
        ws.resultCharBudget - 200 - notes.fold(0, (sum, n) => sum + n.length);
    final shown = <String>[];
    var size = 0;
    var i = lines.length;
    while (i > 0) {
      final text = _summaryLine(lines[i - 1]);
      if (size + text.length + 1 > room && shown.isNotEmpty) break;
      size += text.length + 1;
      shown.add(text);
      i--;
    }
    if (i > 0) {
      final last = lines[i - 1].chapterIndex + 1;
      notes.insert(
        0,
        'Earlier lines are left out, as the list is too long. For them, '
        'call read_summaries with to: $last.',
      );
    }
    return _result(
      call,
      [
        if (shown.isEmpty)
          about.isEmpty
              ? 'No summaries there.'
              : 'No summary line mentions "$about".',
        ...shown.reversed,
        ...notes,
      ].join('\n'),
    );
  }),
);

/// The corrected summary lines an `edit_translation` call carries, by
/// paragraph number.
Map<int, String> _summaryArgument(_Args args, int chapterIndex) {
  final raw = args['summary'];
  if (raw is! Map) return const {};
  final lines = <int, String>{};
  for (final MapEntry(:key, :value) in raw.entries) {
    final at = _alias('$key', 'summary');
    if (at.chapterIndex != chapterIndex) {
      throw ArgumentError('summary must be about the chapter edited.');
    }
    lines[at.number] = SummaryText.single(value);
  }
  return lines;
}

mpa.RegisteredTool _editSummary(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'edit_summary',
    description:
        'Correct the summary line of a paragraph, or add one, when the '
        'translation is right and the summary is not. Giving a line marked '
        '(may be outdated) as it is says it is still right. A chapter has '
        'about one line for each 1,000 tokens of its translation, and '
        'read_chapter says how many that is: only what later chapters may '
        'refer back to, each line on the paragraph where it happens. The '
        'user approves it first.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'paragraph': {'type': 'string', 'description': 'Alias like c12.3.'},
        'line': {
          'type': 'string',
          'description':
              'What happens there, in one short English sentence with names: '
              'who did what to whom. Empty to remove the line.',
        },
        'reason': {'type': 'string', 'description': 'Why, in a few words.'},
      },
      'required': ['paragraph', 'line'],
    },
  ),
  handler: _safe((call, _) async {
    final at = _alias(call.arguments['paragraph'] as String?, 'paragraph');
    final edit = await ws.repository.setSummary(
      bookId: ws.bookId,
      chapterIndex: at.chapterIndex,
      number: at.number,
      text: SummaryText.single(call.arguments['line']),
      turnId: ws.turnId,
    );
    if (edit.summaries.isNotEmpty) ws.onEdit(edit);
    return _result(call, 'Applied: ${edit.description}.');
  }),
);

String _bookTitleLine(BookTitles t) =>
    'Book title: 「${t.original}」 → '
    '${t.translated.isEmpty ? '(no English title yet)' : '"${t.translated}"'}';

String _chapterLine(ChapterCounts c) {
  final english = c.translatedTitle.trim();
  final issues = c.errors + c.warnings;
  return [
    'Chapter ${c.chapterIndex + 1}: 「${c.title}」 → '
        '${english.isEmpty ? '(no English title yet)' : '"$english"'}',
    '${c.paragraphs} paragraphs',
    if (!c.hasText)
      'not translated'
    else if (!c.isTranslated)
      '${c.untranslated} not translated',
    if (issues > 0) '$issues issue(s)',
  ].join(' · ');
}

mpa.RegisteredTool _listChapters(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_chapters',
    description:
        'List the book title, its synopsis and tags, and every chapter with '
        'its number, original '
        'Japanese title, English title, paragraph count and issue count. '
        'Limit long books with from/to chapter numbers.',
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
        if (c.chapterIndex + 1 >= from && (to == null || c.chapterIndex < to))
          c,
    ];
    final titles = await ws.repository.bookTitles(ws.bookId);
    final lines = [
      _bookTitleLine(titles),
      if (titles.synopsis.isNotEmpty) 'Synopsis: ${titles.synopsis}',
      if (titles.tags.isNotEmpty) 'Tags: ${titles.tags.join(', ')}',
      if (chapters.isEmpty) 'No chapters in that range.',
      for (final c in chapters) _chapterLine(c),
    ];
    return _result(call, lines.join('\n'));
  }),
);

mpa.RegisteredTool _updateTasks(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'update_tasks',
    description:
        'Keep the task list of a longer job. The user sees it, and you get '
        'it with each new message while steps are open, also when the '
        'earlier conversation is gone. Each call replaces the whole list. An '
        'empty list removes it.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'tasks': {
          'type': 'array',
          'description':
              'Every step in order, at most ${EditorTaskList.maxTasks}.',
          'items': {
            'type': 'object',
            'properties': {
              'task': {
                'type': 'string',
                'description': 'A few words, naming the chapters it is about.',
              },
              'status': {
                'type': 'string',
                'enum': ['todo', 'doing', 'done'],
              },
            },
            'required': ['task', 'status'],
          },
        },
        'notes': {
          'type': 'string',
          'description':
              'What you must still know for the rest of the job: what the '
              'user asked for, what was decided, what you found and where '
              '(aliases). Give it anew each time.',
        },
      },
      'required': ['tasks'],
    },
  ),
  handler: _safe((call, _) async {
    final list = EditorTaskList.fromArguments(call.arguments);
    ws.onTasks?.call(list);
    return _result(
      call,
      list.tasks.isEmpty
          ? 'The task list is removed.'
          : 'Saved: ${list.doneCount} of ${list.tasks.length} done.',
    );
  }),
);

mpa.RegisteredTool _listGlossary(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_glossary',
    description:
        'List the glossary the book is translated with: Japanese term, '
        'reading, English, gender, aliases and notes. Narrow it with query, which '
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
            '${g.gender == null ? '' : ' · ${g.gender}'}'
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

/// The most matches one search lists; the rest are counted by chapter.
const _searchHits = 25;

/// A place in the book: a chapter and a paragraph of it, or its end.
typedef UserPlace = ({int chapterIndex, int? number});

int _compare(FoundParagraph found, UserPlace place) =>
    found.chapterIndex != place.chapterIndex
    ? found.chapterIndex.compareTo(place.chapterIndex)
    : place.number == null
    ? 0
    : found.number.compareTo(place.number!);

/// "chapter 12 (3), chapter 14 (1)" for matches that aren't listed, the
/// nearest chapters first.
String _matchesByChapter(Iterable<FoundParagraph> found) {
  final counts = <int, int>{};
  for (final f in found) {
    counts.update(f.chapterIndex + 1, (n) => n + 1, ifAbsent: () => 1);
  }
  final shown = counts.entries.take(15);
  return '${shown.map((e) => 'chapter ${e.key} (${e.value})').join(', ')}'
      '${counts.length > shown.length ? ' and ${counts.length - shown.length} more chapters' : ''}';
}

/// The part of [text] around its first match of [query] (lower case), about
/// [length] characters. A shorter text comes whole; "…" marks a cut.
String _excerpt(String text, String query, int length) {
  if (text.length <= length) return text;
  final spare = math.max(0, length - query.length) ~/ 2;
  final at = math.max(0, text.toLowerCase().indexOf(query));
  var start = (at - spare).clamp(0, text.length - length);
  var end = math.min(text.length, math.max(start + length, at + query.length));
  // Never half of a character stored in two.
  bool splits(int i) =>
      i > 0 && i < text.length && (text.codeUnitAt(i) & 0xFC00) == 0xDC00;
  if (splits(start)) start--;
  if (splits(end)) end++;
  return '${start > 0 ? '…' : ''}${text.substring(start, end)}'
      '${end < text.length ? '…' : ''}';
}

mpa.RegisteredTool _search(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'search',
    description:
        'Find paragraphs whose translation or source contains some text. '
        'Case-insensitive. Lists up to $_searchHits matches in the order of '
        'the book: those nearest the place the user is at, looking back from '
        'it first, and says how many more there are before and after them. '
        'A long paragraph is shown only around the match, with … where it is '
        'cut: read it with read_chapter before you edit it.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {'type': 'string'},
        'in': {
          'type': 'string',
          'enum': ['translation', 'source', 'both'],
        },
        'chapter': {
          'type': 'integer',
          'description': 'Search only this chapter. Omit for the whole book.',
        },
        'before': {
          'type': 'string',
          'description':
              'List the last matches before this alias, like c12.3, to go '
              'further back.',
        },
        'after': {
          'type': 'string',
          'description':
              'List the first matches after this alias, like c12.3, to go '
              'on from an earlier search. c1.0 starts from the beginning.',
        },
      },
      'required': ['query'],
    },
  ),
  handler: _safe((call, _) async {
    final args = call.arguments;
    final query = '${args['query'] ?? ''}'.toLowerCase();
    if (query.trim().isEmpty) throw ArgumentError('query is empty.');
    final where = '${args['in'] ?? 'both'}';
    UserPlace? named(String key) {
      final value = '${args[key] ?? ''}'.trim();
      if (value.isEmpty) return null;
      final at = _alias(value, key);
      return (chapterIndex: at.chapterIndex, number: at.number);
    }

    final only = _optChapter(args);
    final before = named('before');
    final after = named('after');
    final all = await ws.repository.find(
      ws.bookId,
      query,
      inTranslation: where != 'source',
      inSource: where != 'translation',
      chapterIndex: only,
    );
    if (all.isEmpty) return _result(call, 'No matches.');

    /// How many matches come before the first one [passes].
    int firstWhere(bool Function(FoundParagraph) passes) {
      final at = all.indexWhere(passes);
      return at < 0 ? all.length : at;
    }

    // A reader isn't told what comes later unless it is asked for by place.
    final limit = ws.summariesBefore;
    final hidden = limit != null && after == null;
    final readable = hidden
        ? firstWhere(
            (f) =>
                _compare(f, (
                  chapterIndex: limit.chapterIndex,
                  number: limit.number,
                )) >
                0,
          )
        : all.length;
    var first = 0;
    var last = readable;
    if (after != null) {
      first = firstWhere((f) => _compare(f, after) > 0);
      if (before != null) last = firstWhere((f) => _compare(f, before) >= 0);
      last = math.min(last, first + _searchHits);
    } else {
      final place = limit == null ? await ws.readersPlace?.call() : null;
      if (before != null) {
        last = math.min(last, firstWhere((f) => _compare(f, before) >= 0));
      } else if (place != null) {
        // Back from the reader, and on from them only to fill the list.
        last = math.max(
          firstWhere((f) => _compare(f, place) > 0),
          math.min(_searchHits, readable),
        );
      } else if (limit == null) {
        last = math.min(last, _searchHits);
      }
      first = math.max(0, last - _searchHits);
    }
    final shown = first < last
        ? all.sublist(first, last)
        : const <FoundParagraph>[];
    final texts = {
      for (final text in await ws.repository.openChapters(ws.bookId, {
        for (final f in shown) f.chapterIndex,
      }))
        text.chapterIndex: text.document,
    };
    final hits = [
      for (final f in shown)
        if (texts[f.chapterIndex]?.paragraph(f.number) case final p?)
          // A Japanese character is about a token, an English one much less.
          '${p.alias} ${f.inTranslation ? 'EN: ${_excerpt(p.translation ?? '', query, 200)}' : 'JA: ${_excerpt(p.source, query, 80)}'}',
    ];
    String alias(FoundParagraph f) =>
        ChapterText.aliasFor(f.chapterIndex, f.number);
    // Going on in one direction, the model knows what it left behind.
    final earlier = all.sublist(0, after == null ? first : 0);
    final later = all.sublist(
      before == null || after != null ? math.max(first, last) : readable,
      readable,
    );
    return _result(
      call,
      [
        if (earlier.isNotEmpty)
          '${earlier.length} earlier, not listed: '
              '${_matchesByChapter(earlier.reversed)}.'
              '${shown.isEmpty ? '' : ' List them with before: ${alias(shown.first)}.'}',
        if (hits.isEmpty)
          readable == 0 ? 'No matches up to the passage.' : 'No matches there.',
        ...hits,
        if (later.isNotEmpty)
          '${later.length} later, not listed: ${_matchesByChapter(later)}.'
              '${shown.isEmpty ? '' : ' List them with after: ${alias(shown.last)}.'}',
        if (readable < all.length)
          '${all.length - readable} more after the passage, which the reader '
              'has not read yet. Do not tell them what is there. Only for a '
              'change they want everywhere, list them with after: '
              '${ChapterText.aliasFor(limit!.chapterIndex, limit.number)}.',
      ].join('\n'),
    );
  }),
);

mpa.RegisteredTool _listIssues(EditorWorkspace ws) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'list_issues',
    description:
        'List the stored issues (automatic checks, reviews and notes) for '
        'one chapter or the whole book.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'chapter': {'type': 'integer'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final only = _optChapter(call.arguments);
    final lines = <String>[];
    for (final c in await ws.repository.chapters(ws.bookId)) {
      if (only != null && c.chapterIndex != only) continue;
      for (final i in c.issues) {
        lines.add(_issueLine(c.chapterIndex, i));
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
        'use, lengths) again on one chapter or every chapter, and store the '
        'result.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'chapter': {'type': 'integer'},
      },
    },
  ),
  handler: _safe((call, _) async {
    final only = _optChapter(call.arguments);
    final glossary = await ws.loadGlossary();
    final lines = <String>[];
    var checked = 0;
    final busy = <int>[];
    for (final c in await ws.repository.chapters(ws.bookId)) {
      if (only != null && c.chapterIndex != only) continue;
      if (!c.hasText) continue;
      final List<TranslationIssue> issues;
      try {
        issues = await ws.repository.recheck(
          ws.bookId,
          c.chapterIndex,
          glossary,
        );
      } on ChapterBusyException {
        if (only != null) rethrow;
        busy.add(c.number);
        continue;
      }
      checked++;
      for (final i in issues.where((i) => i.origin == IssueOrigin.check)) {
        lines.add(_issueLine(c.chapterIndex, i));
      }
    }
    return _result(
      call,
      [
        lines.isEmpty
            ? 'Checked $checked chapter(s): no problems found.'
            : 'Checked $checked chapter(s):\n${lines.take(80).join('\n')}',
        if (busy.isNotEmpty)
          'Not checked, being translated right now: chapter '
              '${busy.join(', ')}.',
      ].join('\n'),
    );
  }),
);

mpa.RegisteredTool _findLeftoverJapanese(
  EditorWorkspace ws,
  LanguagePair languages,
) => mpa.RegisteredTool(
  definition: mpa.ToolDefinition(
    name: 'find_leftover_japanese',
    description:
        'Find translated paragraphs that still contain Japanese, across '
        'the whole book.',
    inputSchema: {'type': 'object', 'properties': <String, dynamic>{}},
  ),
  handler: _safe((call, _) async {
    final hits = <String>[];
    await for (final chapters in ws.repository.database.chapterTextsInTurn(
      ws.bookId,
    )) {
      for (final p in chapters.expand((c) => c.paragraphs)) {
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
        'paragraph': {'type': 'string', 'description': 'Alias like c12.3.'},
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
    final (:chapterIndex, :number) = _alias(alias, 'paragraph');
    final chapter = await ws.repository.chapter(ws.bookId, chapterIndex);
    final paragraph = chapter.document.paragraph(number);
    if (paragraph == null) {
      throw ArgumentError(
        '$alias is not a paragraph of chapter ${chapterIndex + 1}.',
      );
    }
    final canonical = paragraph.alias;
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
      chapterIndex,
      TranslationIssue(
        code: 'review',
        severity: severity,
        origin: IssueOrigin.review,
        message: '${args['message'] ?? ''}'.trim(),
        alias: canonical,
        quote: paragraph.translation,
        suggestion: (args['suggestion'] as String?)?.trim(),
      ),
    );
    return _result(call, 'Flagged $canonical.');
  }),
);

mpa.RegisteredTool _editTranslation(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'edit_translation',
    description:
        'Replace the English of the paragraphs from `from` to `to` in one '
        'chapter. `lines` must have exactly one entry for every paragraph in '
        'that range, in order: a range of 4 paragraphs needs 4 lines, and '
        'paragraphs you do not change are copied as they are. For one paragraph, omit `to` and give one line; for '
        'paragraphs far apart, make separate calls. The user approves each '
        'edit before it is applied.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'string', 'description': 'First alias, like c12.3.'},
        'to': {
          'type': 'string',
          'description':
              'Last alias in the same chapter. Omit for one paragraph.',
        },
        'lines': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'The new English, one entry per paragraph from `from` to `to`.',
        },
        'summary': {
          'type': 'object',
          'description':
              'Only when the edit makes a summary line of this chapter '
              'wrong: the corrected line by its alias, like '
              '{"c12.3": "Mira hits Kazuto."}.',
          'additionalProperties': {'type': 'string'},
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
    final chapter = await ws.repository.chapter(ws.bookId, edit.chapterIndex);
    final lines = _cleanLines(chapter.document, edit, call.arguments);
    final applied = await ws.repository.replaceParagraphs(
      bookId: ws.bookId,
      chapterIndex: edit.chapterIndex,
      from: edit.from,
      to: edit.to,
      lines: lines,
      glossary: await ws.loadGlossary(),
      expectedBefore: ws.shownBefore.remove(call.id),
      summaries: _summaryArgument(call.arguments, edit.chapterIndex),
      turnId: ws.turnId,
    );
    final turn = ws.turnId;
    if (turn != null) {
      for (var n = edit.from; n <= edit.to; n++) {
        ws.editedInTurn[ChapterText.aliasFor(edit.chapterIndex, n)] = turn;
      }
    }
    ws.onEdit(applied);
    return _result(call, 'Applied: ${applied.description}.');
  }),
);

mpa.RegisteredTool _replaceText(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'replace_text',
    description:
        'Find a word or phrase in the English and put another in its place, '
        'everywhere in the paragraphs, chapters or book named in `where`. '
        'The rest of each paragraph stays as it is. The user approves all '
        'of it as one change.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'find': {
          'type': 'string',
          'description':
              'The words to replace, exactly as the English has them. Plain '
              'text, not a pattern.',
        },
        'replace': {
          'type': 'string',
          'description': 'What to put there. Empty to take the words out.',
        },
        'where': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'Paragraphs like c12.3, whole chapters like c12, or "book" for '
              'the whole book.',
        },
        'except': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Paragraphs like c12.3 to leave as they are.',
        },
        'match_case': {
          'type': 'boolean',
          'description':
              'Default true. With false, "The hero" is found too when find '
              'is "the hero"; the replacement is put in as written.',
        },
        'whole_words': {
          'type': 'boolean',
          'description':
              'Default true: "Yuki" is found in "Yuki\'s" but not in '
              '"Yukiko".',
        },
        'reason': {
          'type': 'string',
          'description': 'A few words on why, shown to the user.',
        },
      },
      'required': ['find', 'replace', 'where'],
    },
  ),
  handler: _safe((call, _) async {
    final replacement = _replacement(call.arguments);
    final shown = ws.shownBefore.remove(call.id);
    final places = await _placesToReplace(ws, call.arguments, replacement);
    // Only what the card counted is changed: a paragraph that reads
    // differently since, or has the words only now, was not approved.
    final chapters = <int, List<ChapterParagraph>>{};
    final left = <String>[];
    for (final p in places) {
      if (shown == null || shown[p.id] == p.translation) {
        (chapters[p.chapterIndex] ??= []).add(p);
      } else {
        left.add(p.alias);
      }
    }
    final glossary = await ws.loadGlossary();
    final changed = <String>[];
    final failures = <String>[];
    for (final MapEntry(key: chapterIndex, value: paragraphs)
        in chapters.entries) {
      final where = paragraphs.length == 1
          ? paragraphs.single.alias
          : 'chapter ${chapterIndex + 1}';
      try {
        final applied = await ws.repository.replaceLines(
          bookId: ws.bookId,
          chapterIndex: chapterIndex,
          lines: {
            for (final p in paragraphs)
              p.number: replacement.applyTo(p.translation!),
          },
          glossary: glossary,
          expectedBefore: {for (final p in paragraphs) p.number: p.translation},
          turnId: ws.turnId,
          description: '${_replacementLabel(replacement)} in $where',
        );
        ws.onEdit(applied);
        for (final p in paragraphs) {
          changed.add(p.alias);
          if (ws.turnId case final turn?) ws.editedInTurn[p.alias] = turn;
        }
      } on ChapterBusyException catch (e) {
        failures.add('$e');
      } on StaleEditException catch (e) {
        failures.add(e.message);
      }
    }
    final notes = [
      if (left.isNotEmpty)
        'Left as they are, because their text changed after the user was '
            'shown this: ${_someOf(left)}. Read them before you propose it '
            'there again.',
      ...failures,
    ];
    if (changed.isEmpty) {
      return _result(call, 'Not applied. ${notes.join(' ')}', error: true);
    }
    return _result(
      call,
      [
        'Applied: ${_replacementLabel(replacement)} in '
            '${_paragraphCount(changed.length)}: ${_someOf(changed)}.',
        ...notes,
      ].join(' '),
    );
  }),
);

TextReplacement _replacement(_Args args) => TextReplacement(
  find: '${args['find'] ?? ''}',
  replace: '${args['replace'] ?? ''}',
  matchCase: args['match_case'] != false,
  wholeWords: args['whole_words'] != false,
);

String _replacementLabel(TextReplacement r) => r.replace.isEmpty
    ? 'Remove “${r.find}”'
    : 'Replace “${r.find}” with “${r.replace}”';

String _paragraphCount(int count) =>
    count == 1 ? '1 paragraph' : '$count paragraphs';

/// The first of [aliases], so a change all over the book stays short.
String _someOf(List<String> aliases) =>
    '${aliases.take(20).join(', ')}'
    '${aliases.length > 20 ? ' and ${aliases.length - 20} more' : ''}';

/// The names an argument lists, also when the model gave only one.
List<String> _names(Object? value) => [
  for (final name in value is List ? value : [?value])
    if ('$name'.trim().isNotEmpty) '$name'.trim(),
];

final _chapterName = RegExp(r'^c?(\d+)$', caseSensitive: false);

/// The translated paragraphs a `replace_text` call changes, in the book's
/// order. Throws [ArgumentError] when there are none, or when one would be
/// left empty.
Future<List<ChapterParagraph>> _placesToReplace(
  EditorWorkspace ws,
  _Args args,
  TextReplacement replacement,
) async {
  var wholeBook = false;
  final chapters = <int>{};
  final numbers = <int, Set<int>>{};
  final where = _names(args['where']);
  if (where.isEmpty) {
    throw ArgumentError(
      'where must name paragraphs like c12.3, chapters like c12, or "book".',
    );
  }
  for (final name in where) {
    if (name.toLowerCase() == 'book') {
      wholeBook = true;
    } else if (_chapterName.firstMatch(name) case final match?) {
      chapters.add(int.parse(match.group(1)!) - 1);
    } else if (ChapterText.parseAlias(name) case final at?) {
      (numbers[at.chapterIndex] ??= {}).add(at.number);
    } else {
      throw ArgumentError(
        '"$name" is not a place: where takes paragraphs like c12.3, chapters '
        'like c12, or "book".',
      );
    }
  }
  final except = [
    for (final name in _names(args['except'])) _alias(name, 'except'),
  ];

  final indices = {...chapters, ...numbers.keys}.toList()..sort();
  final open = wholeBook
      ? await ws.repository.openChapters(ws.bookId, {
          for (final found in await ws.repository.find(
            ws.bookId,
            replacement.find,
            inSource: false,
          ))
            found.chapterIndex,
        })
      : [
          for (final index in indices)
            await ws.repository.chapter(ws.bookId, index),
        ];
  final searched = <ChapterParagraph>[];
  for (final OpenChapter(:document, chapterIndex: index) in open) {
    final kept = {
      for (final at in except)
        if (at.chapterIndex == index) document.paragraph(at.number)?.id,
    };
    Set<int>? named;
    if (!wholeBook && !chapters.contains(index)) {
      named = {};
      for (final number in numbers[index]!) {
        final p = document.paragraph(number);
        if (p == null) {
          throw ArgumentError(
            '${ChapterText.aliasFor(index, number)} is not a paragraph of '
            'chapter ${document.number}.',
          );
        }
        named.add(p.id);
      }
    }
    searched.addAll([
      for (final p in document.paragraphs)
        if (p.isTranslated &&
            !kept.contains(p.id) &&
            (named == null || named.contains(p.id)))
          p,
    ]);
  }

  final found = [
    for (final p in searched)
      if (replacement.countIn(p.translation!) > 0) p,
  ];
  if (found.isEmpty) {
    final loose = TextReplacement(
      find: replacement.find,
      replace: replacement.replace,
      matchCase: false,
      wholeWords: false,
    );
    final near = [
      for (final p in searched)
        if (loose.countIn(p.translation!) > 0) p.alias,
    ];
    throw ArgumentError(
      'The translation there has no “${replacement.find}”.'
      '${near.isEmpty ? '' : ' With other capitals or inside longer words it is in ${_someOf(near)}: see match_case and whole_words.'}',
    );
  }
  final changing = [
    for (final p in found)
      if (replacement.applyTo(p.translation!) != p.translation) p,
  ];
  if (changing.isEmpty) throw ArgumentError(_nothingToChange);
  final emptied = [
    for (final p in changing)
      if (ReviewRepository.tidied(replacement.applyTo(p.translation!)).isEmpty)
        p.alias,
  ];
  if (emptied.isNotEmpty) {
    throw ArgumentError(
      'This would leave ${_someOf(emptied)} empty, and a paragraph cannot '
      'be. Leave them out with except.',
    );
  }
  return changing;
}

mpa.RegisteredTool _updateGlossary(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'update_glossary',
    description:
        'Add a glossary term or change its English, reading or gender. '
        'Leave out what stays as it is. Future translations and '
        'checks use it. It does not change text already translated.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'term': {'type': 'string', 'description': 'The Japanese term.'},
        'preferred_en': {'type': 'string'},
        'reading': {
          'type': 'string',
          'description': 'How the Japanese is read, in kana.',
        },
        'gender': {
          'type': 'string',
          'enum': ['male', 'female'],
          'description': 'For a person, as the book has it.',
        },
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
        reading: (args['reading'] as String?) ?? existing?.reading,
        gender: GlossaryEntry.genderOf(args['gender']) ?? existing?.gender,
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

mpa.RegisteredTool _shiftTranslations(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'shift_translations',
    description:
        'Move the English of a stretch of paragraphs one paragraph down or '
        'up, with its notes; the Japanese stays. down: `from` was skipped in '
        'the translation and holds the English of the paragraph after it; '
        '`from` is left without a translation. up: `from` holds the rest of '
        'the paragraph above it; its English joins that one, and the last '
        'paragraph is left without. The user approves it first.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'from': {'type': 'string', 'description': 'First alias, like c12.3.'},
        'to': {
          'type': 'string',
          'description':
              'Last alias, in the same chapter. Omit for the end of the '
              'chapter.',
        },
        'direction': {
          'type': 'string',
          'enum': ['down', 'up'],
        },
        'reason': {'type': 'string', 'description': 'Why, in one sentence.'},
      },
      'required': ['from', 'direction'],
    },
  ),
  handler: _safe((call, _) async {
    final target = _shiftTarget(call.arguments);
    final applied = await ws.repository.shift(
      bookId: ws.bookId,
      chapterIndex: target.chapterIndex,
      from: target.from,
      to: target.to,
      down: target.down,
      glossary: await ws.loadGlossary(),
      expectedBefore: ws.shownBefore.remove(call.id),
      turnId: ws.turnId,
    );
    ws.onEdit(applied);
    final chapter = await ws.repository.chapter(ws.bookId, target.chapterIndex);
    final open = [
      for (final p in chapter.document.paragraphs)
        if (!p.isTranslated) p.alias,
    ];
    return _result(
      call,
      'Applied: ${applied.description}.'
      '${open.isEmpty ? '' : ' Not translated now: ${open.take(8).join(', ')}.'}',
    );
  }),
);

({int chapterIndex, int from, int? to, bool down}) _shiftTarget(_Args args) {
  final from = _alias(args['from'] as String?, 'from');
  final toAlias = args['to'];
  final to = toAlias is String && toAlias.trim().isNotEmpty
      ? _alias(toAlias, 'to')
      : null;
  if (to != null && to.chapterIndex != from.chapterIndex) {
    throw ArgumentError('from and to must be in the same chapter.');
  }
  final direction = args['direction'];
  if (direction != 'down' && direction != 'up') {
    throw ArgumentError('direction must be down or up.');
  }
  return (
    chapterIndex: from.chapterIndex,
    from: from.number,
    to: to?.number,
    down: direction == 'down',
  );
}

mpa.RegisteredTool _joinOrSplit(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'join_or_split',
    description:
        'join: make neighbouring paragraphs one, for a sentence the original '
        'breaks over them; `lines` holds one entry, the translation of the '
        'whole. split: take a joined paragraph apart again into the lines of '
        'the original it was joined from; `lines` holds one entry for each '
        'of them. A paragraph that is one line of the original cannot be '
        'split. The user approves it first.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'action': {
          'type': 'string',
          'enum': ['join', 'split'],
        },
        'from': {
          'type': 'string',
          'description':
              'First alias to join, like c12.3, or the one to split.',
        },
        'to': {
          'type': 'string',
          'description':
              'Last alias to join, in the same chapter. Omit for the '
              'paragraph after `from`, and when splitting.',
        },
        'lines': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'The new English, one entry per paragraph there is afterwards.',
        },
        'reason': {'type': 'string', 'description': 'Why, in one sentence.'},
      },
      'required': ['action', 'from', 'lines'],
    },
  ),
  handler: _safe((call, _) async {
    final target = await _regroupTarget(ws, call.arguments);
    final applied = await ws.repository.regroup(
      bookId: ws.bookId,
      chapterIndex: target.chapterIndex,
      join: target.join,
      from: target.from,
      to: target.to,
      lines: target.lines,
      glossary: await ws.loadGlossary(),
      expectedBefore: ws.shownBefore.remove(call.id),
      turnId: ws.turnId,
    );
    final chapter = await ws.repository.chapter(ws.bookId, target.chapterIndex);
    final now = [
      for (final p in chapter.document.range(target.from, target.to)) p.alias,
    ];
    if (ws.turnId case final turn?) {
      for (final alias in now) {
        ws.editedInTurn[alias] = turn;
      }
    }
    ws.onEdit(applied);
    return _result(
      call,
      'Applied: ${applied.description}. '
      '${target.join ? 'It is ${now.single} now' : 'They are ${now.join(', ')} now'}; '
      'the other paragraphs keep their names.',
    );
  }),
);

/// What a `join_or_split` call names, from the first line of the original to
/// the last, with its new lines as they are shown and saved.
Future<
  ({
    ChapterText document,
    int chapterIndex,
    bool join,
    int from,
    int to,
    List<String> lines,
  })
>
_regroupTarget(EditorWorkspace ws, _Args args) async {
  final action = args['action'];
  if (action != 'join' && action != 'split') {
    throw ArgumentError('action must be join or split.');
  }
  final join = action == 'join';
  final from = _alias(args['from'] as String?, 'from');
  final given = args['lines'];
  if (given is! List) throw ArgumentError('lines must be a list of strings.');
  final document = (await ws.repository.chapter(
    ws.bookId,
    from.chapterIndex,
  )).document;
  final first = document.paragraph(from.number);
  if (first == null) {
    throw ArgumentError(
      '${ChapterText.aliasFor(from.chapterIndex, from.number)} is not a '
      'paragraph of the book.',
    );
  }
  var last = first;
  if (join) {
    final toAlias = args['to'];
    if (toAlias is String && toAlias.trim().isNotEmpty) {
      final to = _alias(toAlias, 'to');
      if (to.chapterIndex != from.chapterIndex) {
        throw ArgumentError('from and to must be in the same chapter.');
      }
      final named = document.paragraph(to.number);
      if (named == null) {
        throw ArgumentError('$toAlias is not a paragraph of the chapter.');
      }
      last = named;
    } else {
      final next = document.indexOf(from.number) + 1;
      if (next >= document.paragraphs.length) {
        throw ArgumentError('${first.alias} is the last of its chapter.');
      }
      last = document.paragraphs[next];
    }
    if (given.length != 1) {
      throw ArgumentError(
        'A join makes one paragraph, so lines needs exactly 1 entry with the '
        'translation of the whole; you gave ${given.length}.',
      );
    }
  }
  final range = document.range(first.number, last.lastNumber);
  final source = range.map((p) => p.source).join();
  final lines = [
    for (final line in given)
      ReviewRepository.tidied(
        [
          for (final part in '$line'.split('\n'))
            HtmlDebris.stripLine(part, source: source),
        ].join('\n'),
      ),
  ];
  return (
    document: document,
    chapterIndex: from.chapterIndex,
    join: join,
    from: first.number,
    to: last.lastNumber,
    lines: [
      for (final line in lines)
        join
            ? DialogueQuotes.restore(
                source: source,
                before: range.map((p) => p.translation ?? '').join(' ').trim(),
                after: line,
              )
            : line,
    ],
  );
}

mpa.RegisteredTool _retranslate(EditorWorkspace ws) => mpa.RegisteredTool(
  policy: mpa.ToolExecutionPolicy.requiresApproval,
  definition: mpa.ToolDefinition(
    name: 'retranslate_chapters',
    description:
        'Translate whole chapters again from the Japanese, replacing their '
        'current English, or with only_missing just the paragraphs that '
        'have none. Use it for chapters that are untranslated or broken '
        'throughout; prefer edit_translation for local fixes.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'chapters': {
          'type': 'array',
          'items': {'type': 'integer'},
          'description': 'Chapter numbers.',
        },
        'only_missing': {
          'type': 'boolean',
          'description': 'Keep what is translated. Default false.',
        },
      },
      'required': ['chapters'],
    },
  ),
  handler: _safe((call, cancelToken) async {
    final raw = call.arguments['chapters'];
    if (raw is! List || raw.isEmpty) {
      throw ArgumentError('chapters must list at least one chapter number.');
    }
    final lines = <String>[];
    for (final c in raw) {
      final number = c is num ? c.toInt() : int.tryParse('$c');
      if (number == null) continue;
      lines.add(
        await ws.retranslate(
          number - 1,
          cancelToken,
          ws.turnId,
          onlyMissing: call.arguments['only_missing'] == true,
        ),
      );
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
        'rest of the chapter. Either name the paragraphs, or leave them out '
        'to redo every paragraph with one of the given flags, in one chapter '
        'or the whole book. The new lines are checked again afterwards.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'paragraphs': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Aliases like c12.3. Omit to use flags instead.',
        },
        'chapter': {
          'type': 'integer',
          'description': 'Only this chapter. Omit for the whole book.',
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
    var targets = await ws.repository.passagesToRedo(
      ws.bookId,
      kinds: kinds,
      onlyChapter: _optChapter(args),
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
            chapterIndex: t.chapterIndex,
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

/// The chapter and paragraph range an `edit_translation` call targets.
class EditTarget {
  const EditTarget(this.chapterIndex, this.from, this.to);
  final int chapterIndex;
  final int from;
  final int to;
}

Future<EditTarget> previewTarget(Map<String, dynamic> args) async {
  final from = _alias(args['from'] as String?, 'from');
  var to = from.number;
  final toAlias = args['to'];
  if (toAlias is String && toAlias.trim().isNotEmpty) {
    final end = _alias(toAlias, 'to');
    if (end.chapterIndex != from.chapterIndex) {
      throw ArgumentError('from and to must be in the same chapter.');
    }
    to = end.number;
  }
  final lines = args['lines'];
  if (lines is! List) throw ArgumentError('lines must be a list of strings.');
  return EditTarget(from.chapterIndex, from.number, to);
}

/// The new lines of an `edit_translation` call as they are shown and saved:
/// without HTML tags, and with the quotes the model left off its dialogue.
List<String> _cleanLines(
  ChapterText document,
  EditTarget target,
  Map<String, dynamic> args,
) {
  final range = document.range(target.from, target.to);
  return [
    for (final (i, line) in (args['lines'] as List).indexed)
      if (i >= range.length)
        '$line'
      else
        DialogueQuotes.restore(
          source: range[i].source,
          before: range[i].translation ?? '',
          after: [
            for (final part in '$line'.split('\n'))
              HtmlDebris.stripLine(part, source: range[i].source),
          ].join('\n'),
        ),
  ];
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

/// How many paragraphs the approval card of a move shows.
const _shiftRowsShown = 6;

/// How many paragraphs the approval card of a `replace_text` call holds: it
/// is stored with the chat, and a name can be in thousands.
const _replaceRowsShown = 100;

/// The summary lines [lines] changes, as rows of the approval card.
Future<List<({String alias, String source, String before, String after})>>
_summaryRows(
  EditorWorkspace ws,
  ChapterText document,
  Map<int, String> lines,
) async {
  if (lines.isEmpty) return const [];
  final stored = await ws.repository.summaryOf(document.chapterId);
  final rows = <({String alias, String source, String before, String after})>[];
  for (final MapEntry(key: number, value: text) in lines.entries) {
    final p = document.paragraph(number);
    if (p == null) {
      throw ArgumentError(
        '${ChapterText.aliasFor(document.chapterIndex, number)} is not a '
        'paragraph of chapter ${document.number}.',
      );
    }
    rows.add((
      alias: 'Summary at ${p.alias}',
      source: '',
      before: stored
          .where((l) => l.number == p.number)
          .map((l) => l.text)
          .join('\n'),
      after: text,
    ));
  }
  return rows;
}

/// Tells the model that a proposal is what the book already says, most
/// often one it made before and the user approved.
const _nothingToChange =
    'the text already reads exactly like this, so there is nothing to '
    'change. If you proposed this before, it has been applied.';

/// Describes a proposed call for the approval card.
Future<EditPreview> previewCall(EditorWorkspace ws, mpa.ToolCall call) async {
  final args = call.arguments;
  switch (call.name) {
    case 'edit_translation':
      try {
        final target = await previewTarget(args);
        final chapter = await ws.repository.chapter(
          ws.bookId,
          target.chapterIndex,
        );
        final lines = _cleanLines(chapter.document, target, args);
        final range = chapter.document.range(target.from, target.to);
        ws.shownBefore[call.id] = {
          for (final p in range) p.number: p.translation,
        };
        final rows = [
          for (final (i, p) in range.indexed)
            (
              alias: p.alias,
              source: p.source,
              before: p.translation ?? '',
              after: i < lines.length ? lines[i] : '',
            ),
        ];
        rows.addAll(
          await _summaryRows(
            ws,
            chapter.document,
            _summaryArgument(args, target.chapterIndex),
          ),
        );
        // The same checks the edit runs, so a call that cannot apply goes
        // back to the model at once instead of waiting for the user.
        String? error;
        try {
          ReviewRepository.replaced(
            chapter.document,
            target.from,
            target.to,
            lines,
          );
        } on ArgumentError catch (e) {
          error = '${e.message}';
        }
        if (error == null && rows.every((r) => r.before == r.after)) {
          error = _nothingToChange;
        }
        return EditPreview(
          title:
              'Edit ${ReviewRepository.rangeLabel(target.chapterIndex, target.from, target.to)}',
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
    case 'replace_text':
      try {
        final replacement = _replacement(args);
        final places = await _placesToReplace(ws, args, replacement);
        ws.shownBefore[call.id] = {for (final p in places) p.id: p.translation};
        final count = places.fold(
          0,
          (sum, p) => sum + replacement.countIn(p.translation!),
        );
        final chapters = {for (final p in places) p.chapterIndex}.length;
        return EditPreview(
          title: _replacementLabel(replacement),
          rows: [
            for (final p in places.take(_replaceRowsShown))
              (
                alias: p.alias,
                source: p.source,
                before: p.translation!,
                after: ReviewRepository.tidied(
                  replacement.applyTo(p.translation!),
                ),
              ),
          ],
          reason: [
            '${args['reason'] ?? ''}'.trim(),
            '${count == 1 ? '1 place' : '$count places'} in '
                '${_paragraphCount(places.length)}'
                '${chapters == 1 ? '' : ' of $chapters chapters'}.',
            if (places.length > _replaceRowsShown)
              'The first $_replaceRowsShown paragraphs are listed.',
          ].where((line) => line.isNotEmpty).join('\n'),
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: 'Replace “${args['find'] ?? ''}”',
          rows: const [],
          error: '${e.message}',
        );
      }
    case 'edit_summary':
      try {
        final at = _alias(args['paragraph'] as String?, 'paragraph');
        final chapter = await ws.repository.chapter(ws.bookId, at.chapterIndex);
        return EditPreview(
          title: 'Correct the summary',
          rows: await _summaryRows(ws, chapter.document, {
            at.number: SummaryText.single(args['line']),
          }),
          reason: args['reason'] as String?,
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: 'Correct the summary',
          rows: const [],
          error: '${e.message}',
        );
      }
    case 'shift_translations':
      try {
        final target = _shiftTarget(args);
        final chapter = await ws.repository.chapter(
          ws.bookId,
          target.chapterIndex,
        );
        final shifted = shiftTranslations(
          chapter.document,
          from: target.from,
          to: target.to,
          down: target.down,
        ).text;
        final changed = [
          for (final (i, p) in chapter.document.paragraphs.indexed)
            if (p.translation != shifted.paragraphs[i].translation)
              (p, shifted.paragraphs[i].translation),
        ];
        ws.shownBefore[call.id] = {
          for (final (p, _) in changed) p.number: p.translation,
        };
        final from = ChapterText.aliasFor(target.chapterIndex, target.from);
        final to = target.to == null
            ? 'the end of the chapter'
            : ChapterText.aliasFor(target.chapterIndex, target.to!);
        return EditPreview(
          title:
              'Move translations ${target.down ? 'down' : 'up'} by one, '
              'from $from to $to',
          rows: [
            for (final (p, after) in changed.take(_shiftRowsShown))
              (
                alias: p.alias,
                source: p.source,
                before: p.translation ?? '',
                after: after ?? '',
              ),
          ],
          reason: [
            '${args['reason'] ?? ''}'.trim(),
            if (changed.length > _shiftRowsShown)
              'And ${changed.length - _shiftRowsShown} more paragraphs after '
                  'these.',
          ].join(' ').trim(),
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: 'Move translations',
          rows: const [],
          error: '${e.message}',
        );
      }
    case 'join_or_split':
      try {
        final target = await _regroupTarget(ws, args);
        final range = target.document.range(target.from, target.to);
        ws.shownBefore[call.id] = {
          for (final p in range) p.number: p.translation,
        };
        // The same checks the change runs, so a call that cannot apply goes
        // back to the model at once.
        if (target.join) {
          joinedInto(
            target.document,
            from: target.from,
            to: target.to,
            line: target.lines.single,
          );
        } else {
          splitInto(target.document, number: target.from, lines: target.lines);
        }
        return EditPreview(
          title: target.join
              ? 'Join ${range.first.alias} to ${range.last.alias} into one '
                    'paragraph'
              : 'Split ${range.first.alias} into ${target.lines.length} '
                    'paragraphs',
          rows: [
            (
              alias: range.first.alias,
              source: [
                for (final p in range)
                  for (final row in p.rows) Furigana.strip(row.source),
              ].join(target.join ? '' : '\n'),
              before: range.map((p) => p.translation ?? '').join('\n').trim(),
              after: target.lines.join('\n'),
            ),
          ],
          reason: args['reason'] as String?,
        );
      } on ArgumentError catch (e) {
        return EditPreview(
          title: args['action'] == 'split'
              ? 'Split a paragraph'
              : 'Join paragraphs',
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
            error: book.translated.trim() == title ? _nothingToChange : null,
          );
        }
        final chapter = await ws.repository.chapterTitle(ws.bookId, number - 1);
        return EditPreview(
          title: 'Title of chapter $number',
          rows: [
            if (chapter != null)
              (
                alias: 'Chapter $number',
                source: chapter.title,
                before: chapter.translatedTitle.trim(),
                after: title,
              ),
          ],
          reason: args['reason'] as String?,
          error: chapter == null
              ? 'There is no chapter $number.'
              : chapter.translatedTitle.trim() == title
              ? _nothingToChange
              : null,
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
      final where = args['chapter'] == null
          ? 'the whole book'
          : 'chapter ${args['chapter']}';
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
    case 'retranslate_chapters':
      final chapters = (args['chapters'] as List?)?.join(', ');
      return args['only_missing'] == true
          ? EditPreview(
              title: 'Translate what is missing in chapter $chapters',
              rows: const [],
            )
          : EditPreview(
              title: 'Translate again: chapter $chapters',
              rows: const [],
              reason: 'Replaces the current English of these chapters.',
            );
    default:
      return EditPreview(
        title: call.name,
        rows: const [],
        reason: jsonEncode(args),
      );
  }
}
