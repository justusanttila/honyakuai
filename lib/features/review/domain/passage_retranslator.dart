import 'package:dio/dio.dart';

import '../../../core/language/language_profile.dart';
import '../../../core/text/furigana.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/services/constants.dart';
import '../../translation/domain/services/html_debris.dart';
import 'dialogue_quotes.dart';
import 'review_repository.dart';
import 'translation_issue.dart';

/// Issue codes that call for a new translation of the paragraph.
abstract final class PassageFlagKind {
  static const leftoverJapanese = 'leftover_japanese';
  static const reading = readerFlagCode;
  static const glossary = 'glossary';
  static const brokenCharacter = 'broken_character';

  static const all = {leftoverJapanese, reading, glossary, brokenCharacter};

  static String label(String code) => switch (code) {
    leftoverJapanese => 'Left untranslated',
    reading => 'Flagged while reading',
    glossary => 'Glossary term not used',
    brokenCharacter => 'Broken character (\uFFFD)',
    _ => code,
  };
}

/// One paragraph to translate again, with why.
class PassageTarget {
  const PassageTarget({
    required this.chapterIndex,
    required this.number,
    required this.source,
    required this.translation,
    this.reasons = const [],
  });

  final int chapterIndex;
  final int number;
  final String source;
  final String? translation;

  /// What is wrong with the current English, for the model.
  final List<String> reasons;

  String get alias => ChapterText.aliasFor(chapterIndex, number);
}

/// The paragraphs of [chapters] that carry an issue whose code is in
/// [kinds]. [onlyChapter] limits it to the one at that index; [aliases], when given,
/// picks paragraphs whatever their issues.
List<PassageTarget> flaggedPassages(
  Iterable<OpenChapter> chapters, {
  Set<String> kinds = PassageFlagKind.all,
  int? onlyChapter,
  Set<String>? aliases,
}) {
  final targets = <PassageTarget>[];
  for (final chapter in chapters) {
    if (onlyChapter != null && chapter.chapterIndex != onlyChapter) continue;
    final reasons = <String, List<String>>{};
    for (final issue in chapter.issues) {
      final alias = issue.alias;
      if (alias == null) continue;
      if (aliases == null && !kinds.contains(issue.code)) continue;
      reasons.putIfAbsent(alias, () => []).add(_reason(issue));
    }
    for (final p in chapter.document.paragraphs) {
      final picked = aliases == null
          ? reasons.containsKey(p.alias)
          : aliases.contains(p.alias);
      if (!picked || p.source.trim().isEmpty) continue;
      targets.add(
        PassageTarget(
          chapterIndex: chapter.chapterIndex,
          number: p.number,
          source: p.source,
          translation: p.translation,
          reasons: reasons[p.alias] ?? const [],
        ),
      );
    }
  }
  return targets;
}

/// The issues "Fix flagged" has the assistant go through, by paragraph and
/// in the order of the book. Glossary notes are often fine as they are, so
/// they count only when nothing else is flagged.
Map<String, List<TranslationIssue>> issuesToFix(
  Iterable<ReviewChapter> chapters,
) {
  Map<String, List<TranslationIssue>> of(Set<String> kinds) {
    final result = <String, List<TranslationIssue>>{};
    for (final chapter in chapters) {
      for (final issue in chapter.issues) {
        final alias = issue.alias;
        if (alias == null || !kinds.contains(issue.code)) continue;
        (result[alias] ??= []).add(issue);
      }
    }
    return result;
  }

  final found = of(PassageFlagKind.all.difference({PassageFlagKind.glossary}));
  return found.isEmpty ? of({PassageFlagKind.glossary}) : found;
}

/// What "Fix flagged" asks the assistant to do about [issues]. Each fix has
/// to be an edit of its own, so its card shows the new words before the user
/// approves it.
String fixFlaggedRequest(Map<String, List<TranslationIssue>> issues) {
  final buffer = StringBuffer(
    'Fix these flagged passages. Read each one in the original with some '
    'context around it, and where the translation is wrong, unclear, '
    'unnatural or incomplete, propose a corrected one with '
    'edit_translation, one edit for each passage, so I can approve them '
    'one by one. If a passage is fine as it is, say so briefly.\n',
  );
  for (final MapEntry(key: alias, value: about) in issues.entries) {
    buffer.write('\n- $alias: ${about.map(_reason).join(' ')}');
  }
  return buffer.toString();
}

String _reason(TranslationIssue issue) {
  final words = issue.quote == null || issue.code == PassageFlagKind.glossary
      ? ''
      : ' ("${issue.quote}")';
  if (issue.code == readerFlagCode) {
    return 'The reader flagged it$words: ${issue.message}';
  }
  return '${issue.message}$words';
}

/// Asks a model for new English for some paragraphs. Gets the prompt and
/// returns new lines by alias.
typedef PassageModel =
    Future<Map<String, String>> Function(
      String systemPrompt,
      String userPrompt, {
      required int maxTokens,
      CancelToken? cancelToken,
    });

/// What a passage run did.
class PassageFixResult {
  PassageFixResult({this.sourceLanguage = 'Japanese'});

  /// The book's language by name, for [summary].
  final String sourceLanguage;

  final List<TranslationEdit> edits = [];

  /// Paragraphs given new English.
  int changed = 0;

  /// Paragraphs the model gave no usable line for.
  final List<String> skipped = [];

  /// Chapters that could not be changed, with why.
  final List<String> failures = [];

  /// Paragraphs that still contain source text afterwards.
  final List<String> stillJapanese = [];

  /// What happened, in a sentence or two; without [again] for paragraphs
  /// that had no translation before.
  String summary({bool again = true}) {
    final end = again ? ' again.' : '.';
    final parts = <String>[
      changed == 1
          ? 'Translated 1 passage$end'
          : 'Translated $changed passages$end',
      if (stillJapanese.isNotEmpty)
        '${stillJapanese.length} still contain $sourceLanguage '
            '(${stillJapanese.take(8).join(', ')}).',
      if (skipped.isNotEmpty)
        'No new line came back for ${skipped.take(8).join(', ')}'
            '${skipped.length > 8 ? ' and ${skipped.length - 8} more' : ''}.',
      ...failures,
    ];
    return parts.join(' ');
  }
}

/// Translates single paragraphs again, with the paragraphs around them as
/// context, and saves them as edits that can be undone. Used for leftover
/// Japanese, reading flags and glossary misses, where translating the whole
/// chapter again would throw away good text.
class PassageRetranslator {
  PassageRetranslator({
    required this.repository,
    required this.bookId,
    required this.model,
    this.contextParagraphs = 3,
    this.maxTargetsPerRequest = 25,
    this.maxSourceCharsPerRequest = 6000,
    this.languages,
  });

  /// The book's language and the one it is translated into; read from the
  /// book when not given.
  final LanguagePair? languages;

  final ReviewRepository repository;
  final String bookId;
  final PassageModel model;

  /// Paragraphs shown before and after each target.
  final int contextParagraphs;
  final int maxTargetsPerRequest;
  final int maxSourceCharsPerRequest;

  /// [systemPrompt] for [pair].
  static String systemPromptFor(LanguagePair pair) {
    final japanese = pair.source.isJapanese && pair.dropsHonorifics
        ? '$systemPrompt ${pair.source.dropHonorificsRule}'
        : systemPrompt;
    if (pair.isJapaneseToEnglish) return japanese;
    final s = pair.source.name;
    final t = pair.target.name;
    if (pair.source.isJapanese) return japanese.replaceAll('English', t);
    return 'You are an expert $t translator of $s novels, fixing single '
        'paragraphs of a translation that is otherwise done. Translate each '
        'paragraph you are given from its $s, naturally and fluently, keeping '
        'the tone, voice and speaking style. Match the surrounding $t: same '
        'names, terms, tense and person. Translate everything into $t, '
        'including terms and sound effects; leave no $s words. Use the '
        'glossary renderings exactly. Keep the quotation marks around '
        'dialogue. $bracketsRule'
        '${pair.translationRules.isEmpty ? '' : ' ${pair.translationRules.join(' ')}'}'
        ' Give one line per paragraph, with no line breaks, and never merge '
        'or split paragraphs.';
  }

  static const systemPrompt =
      'You are an expert English translator of Japanese light novels, fixing '
      'single paragraphs of a translation that is otherwise done. Translate '
      'each paragraph you are given from its Japanese, naturally and '
      'fluently, keeping the tone, voice and speaking style. Match the '
      'surrounding English: same names, terms, tense and person. Translate '
      'everything into English, including names written in kana, terms and '
      'sound effects; leave no Japanese characters. Use the glossary '
      'renderings exactly. Keep the quotation marks around dialogue. '
      '$bracketsRule '
      'Translate -tachi (たち/達) naturally from context '
      '("Kazuto and his friends", "Kazuto\'s group", "they", or the people\'s '
      'names when the scene makes clear who they are), never as "and others", '
      'and never guess names. Give one line per paragraph, with no line breaks, '
      'and never merge or split paragraphs.';

  /// Translates [targets] again and saves each chapter once. Chapters a
  /// running translation still holds are skipped and reported.
  Future<PassageFixResult> run(
    List<PassageTarget> targets, {
    required Future<List<GlossaryEntry>> Function() glossary,
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
    String? turnId,
  }) async {
    final languages = this.languages ?? await repository.languages(bookId);
    final result = PassageFixResult(sourceLanguage: languages.source.name);
    final byChapter = <int, List<PassageTarget>>{};
    for (final t in targets) {
      byChapter.putIfAbsent(t.chapterIndex, () => []).add(t);
    }
    final entries = await glossary();
    var done = 0;
    onProgress?.call(0, targets.length);
    for (final MapEntry(key: chapterIndex, value: wanted)
        in byChapter.entries) {
      if (cancelToken?.isCancelled ?? false) break;
      try {
        final chapter = await repository.chapter(bookId, chapterIndex);
        final lines = <int, String>{};
        for (final chunk in _chunks(wanted)) {
          if (cancelToken?.isCancelled ?? false) break;
          final answer = await model(
            systemPromptFor(languages),
            buildPrompt(
              chapter.document,
              chunk,
              entries,
              context: contextParagraphs,
              languages: languages,
            ),
            maxTokens: _maxTokens(chunk),
            cancelToken: cancelToken,
          );
          for (final t in chunk) {
            final line = _clean(answer[t.alias], t);
            if (line == null) {
              result.skipped.add(t.alias);
            } else if (line != t.translation?.trim()) {
              lines[t.number] = line;
            }
          }
          done += chunk.length;
          onProgress?.call(done, targets.length);
        }
        if (lines.isEmpty) continue;
        final edit = await repository.replaceLines(
          bookId: bookId,
          chapterIndex: chapterIndex,
          lines: lines,
          glossary: entries,
          // Edits made to other paragraphs while the model was answering
          // are kept; a paragraph changed meanwhile is not overwritten.
          expectedBefore: {
            for (final p in chapter.document.paragraphs)
              if (lines.containsKey(p.number)) p.number: p.translation,
          },
          turnId: turnId,
          description: lines.length == 1
              ? 'Translated ${ChapterText.aliasFor(chapterIndex, lines.keys.single)} again'
              : 'Translated ${lines.length} passages of chapter ${chapterIndex + 1} again',
        );
        result.edits.add(edit);
        result.changed += lines.length;
        final after = await repository.chapter(bookId, chapterIndex);
        for (final issue in after.issues) {
          if (issue.code == PassageFlagKind.leftoverJapanese &&
              issue.alias != null &&
              lines.keys.any(
                (n) => ChapterText.aliasFor(chapterIndex, n) == issue.alias,
              )) {
            result.stillJapanese.add(issue.alias!);
          }
        }
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) break;
        result.failures.add(
          'Chapter ${chapterIndex + 1} failed: ${e.message ?? e}.',
        );
      } on ChapterBusyException catch (e) {
        result.failures.add('$e');
      } on StaleEditException catch (e) {
        result.failures.add(e.message);
      } on ArgumentError catch (e) {
        result.failures.add('Chapter ${chapterIndex + 1}: ${e.message}');
      }
    }
    return result;
  }

  Iterable<List<PassageTarget>> _chunks(List<PassageTarget> targets) sync* {
    var chunk = <PassageTarget>[];
    var chars = 0;
    for (final t in targets) {
      if (chunk.isNotEmpty &&
          (chunk.length >= maxTargetsPerRequest ||
              chars + t.source.length > maxSourceCharsPerRequest)) {
        yield chunk;
        chunk = [];
        chars = 0;
      }
      chunk.add(t);
      chars += t.source.length;
    }
    if (chunk.isNotEmpty) yield chunk;
  }

  /// Room for the answer plus a thinking model's thinking.
  static int _maxTokens(List<PassageTarget> chunk) {
    final chars = chunk.fold(0, (sum, t) => sum + t.source.length);
    return (chars * 2 + 2000 + 8000).clamp(10000, 32000);
  }

  static String? _clean(String? line, PassageTarget target) {
    if (line == null) return null;
    final text = HtmlDebris.strip(line, source: target.source)
        .replaceAll(RegExp(r'⟦[^⟧]*⟧'), '')
        .replaceAll(RegExp(r'\s*\n\s*'), ' ')
        .trim();
    if (text.isEmpty) return null;
    return DialogueQuotes.restore(
      source: target.source,
      before: target.translation ?? '',
      after: text,
    );
  }

  /// The request for [chunk]: glossary, then each target with the
  /// paragraphs around it.
  static String buildPrompt(
    ChapterText document,
    List<PassageTarget> chunk,
    List<GlossaryEntry> glossary, {
    int context = 3,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final paragraphs = document.paragraphs;
    final src = languages.source.code.split('-').first.toUpperCase();
    final tgt = languages.target.code.split('-').first.toUpperCase();
    final targetName = languages.target.name;
    final wanted = {for (final t in chunk) t.number: t};
    final shown = <int>{};
    for (final t in chunk) {
      final at = document.indexOf(t.number);
      for (var i = at - context; i <= at + context; i++) {
        if (i >= 0 && i < paragraphs.length) shown.add(i);
      }
    }
    final sources = chunk.map((t) => t.source).join('\n');
    final terms = [
      for (final g in glossary)
        if (g.term.trim().isNotEmpty &&
            g.preferredEnglish.trim().isNotEmpty &&
            sources.contains(g.term.trim()))
          g,
    ];

    final buffer = StringBuffer();
    if (terms.isNotEmpty) {
      buffer.writeln('Glossary (use these renderings):');
      for (final g in terms) {
        final notes = g.notes?.trim();
        buffer.writeln(
          '- ${g.term} → ${g.preferredEnglish}'
          '${notes == null || notes.isEmpty ? '' : ' ($notes)'}',
        );
      }
      buffer.writeln();
    }
    buffer.writeln(
      'Below is part of a translated chapter. Paragraphs marked FIX need new '
      '$targetName; the others are context only and must not be returned.',
    );
    buffer.writeln();
    final ordered = shown.toList()..sort();
    int? previous;
    final seen = <String>{};
    for (final i in ordered) {
      if (previous != null && i != previous + 1) buffer.writeln('…');
      previous = i;
      final p = paragraphs[i];
      final target = wanted[p.number];
      final source = Furigana.forModel(p.annotatedSource, seen);
      if (target == null) {
        buffer.writeln('${p.alias} (context)');
        buffer.writeln('  $src: $source');
        buffer.writeln('  $tgt: ${p.translation ?? '(not translated)'}');
        continue;
      }
      buffer.writeln('${p.alias} FIX');
      buffer.writeln('  $src: $source');
      buffer.writeln('  Current $tgt: ${p.translation ?? '(not translated)'}');
      for (final reason in target.reasons) {
        buffer.writeln('  Problem: $reason');
      }
    }
    buffer.writeln();
    buffer.writeln(
      'Return a new $targetName line for each FIX paragraph '
      '(${chunk.map((t) => t.alias).join(', ')}), by its alias.',
    );
    return buffer.toString();
  }

  /// Reads `⟦c12.3⟧ text` or `c12.3: text` lines from a text answer, for
  /// models without tool calls.
  static Map<String, String> parseLines(String text) {
    final result = <String, String>{};
    final line = RegExp(
      r'^\s*(?:[-*]\s*)?(?:⟦\s*)?(c\d+\.\d+)(?:\s*⟧)?\s*[:：\-–—]?\s*(.+)$',
      multiLine: true,
    );
    for (final m in line.allMatches(text)) {
      result.putIfAbsent(m.group(1)!, () => m.group(2)!.trim());
    }
    return result;
  }
}

const String submitPassagesToolName = 'submit_passages';

/// A [PassageModel] on [ai]: a forced `submit_passages` tool call where the
/// provider has tool calls, otherwise `alias: line` text.
PassageModel passageModelFor(AIService ai) {
  return (
    String systemPrompt,
    String userPrompt, {
    required int maxTokens,
    CancelToken? cancelToken,
  }) async {
    final messages = [
      {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': userPrompt},
    ];
    if (ai.supportsToolCalls) {
      try {
        final args = await ai.generateWithToolCall(
          messages: messages,
          toolName: submitPassagesToolName,
          toolDescription:
              'Submit the new English for each paragraph marked FIX.',
          inputSchema: {
            'type': 'object',
            'properties': {
              'passages': {
                'type': 'array',
                'items': {
                  'type': 'object',
                  'properties': {
                    'paragraph': {
                      'type': 'string',
                      'description': 'The alias, like c12.3.',
                    },
                    'english': {
                      'type': 'string',
                      'description': 'The new English, one line.',
                    },
                  },
                  'required': ['paragraph', 'english'],
                  'additionalProperties': false,
                },
              },
            },
            'required': ['passages'],
            'additionalProperties': false,
          },
          maxTokens: maxTokens,
          cancelToken: cancelToken,
        );
        return passagesFromToolArguments(args);
      } on ToolNotCalledException catch (e) {
        return PassageRetranslator.parseLines(e.text);
      }
    }
    final text = await ai.generateCompletion(
      messages: [
        messages.first,
        {
          'role': 'user',
          'content':
              '$userPrompt\nAnswer with one line per FIX paragraph, in the '
              'form "c12.3: English", and nothing else.',
        },
      ],
      maxTokens: maxTokens,
      temperature: 0.3,
      cancelToken: cancelToken,
    );
    return PassageRetranslator.parseLines(text);
  };
}

/// Reads `submit_passages` arguments, also accepting a plain alias map.
Map<String, String> passagesFromToolArguments(Map<String, dynamic> args) {
  final result = <String, String>{};
  final list = args['passages'];
  if (list is List) {
    for (final item in list) {
      if (item is! Map) continue;
      final alias = '${item['paragraph'] ?? ''}'
          .replaceAll(RegExp('[⟦⟧]'), '')
          .trim();
      final english = item['english'];
      if (alias.isNotEmpty && english is String) result[alias] = english;
    }
  } else if (list is Map) {
    list.forEach((key, value) {
      if (value is String) result['$key'.trim()] = value;
    });
  }
  return result;
}
