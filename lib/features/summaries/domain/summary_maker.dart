import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:json_repair_flutter/json_repair_flutter.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/language_profile.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../paragraphs/data/chapter_texts.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/services/json_quotes.dart';
import '../../translation/domain/session/batch_sizing.dart';
import 'summary_text.dart';

/// Asks a model for the summaries of some chapters. Returns what it
/// answered, as `SummaryText.linesOf` reads it.
typedef SummaryModel =
    Future<Object?> Function(
      String systemPrompt,
      String userPrompt, {
      required int maxTokens,
      CancelToken? cancelToken,
    });

/// Makes the summaries of chapters that were translated without one, from
/// their translation: it is shorter than the original for a model, and has
/// the names as the book uses them.
class SummaryMaker {
  const SummaryMaker({
    required this.db,
    required this.model,
    required this.languages,
    this.maxTokensPerRequest = 12000,
  });

  final AppDatabase db;
  final SummaryModel model;
  final LanguagePair languages;

  /// How much translation one request reads. A longer chapter goes alone.
  final int maxTokensPerRequest;

  /// The tokens [characters] characters of translation come to.
  static int tokensFor(int characters, LanguagePair languages) =>
      (characters * BatchMeasure.tokensPerCharacter(languages.target.script))
          .round();

  static String systemPromptFor(LanguagePair languages) =>
      'You wrote the ${languages.target.name} translation of this novel. Now '
      'you note what happens in it, so that earlier events can be found when '
      'later text refers to them. You get chapters with their paragraphs '
      'numbered, and for each how many summary lines to write. '
      '${SummaryText.instructions(languages)}';

  /// Makes what is missing in [bookId], saving after each request, so what
  /// is done stays when it is stopped. Returns how many chapters got no
  /// usable answer.
  Future<int> run(
    String bookId, {
    CancelToken? cancelToken,
    void Function(int done, int total)? onProgress,
  }) async {
    final ids = await db.summariesDao.chaptersWithout(bookId);
    var done = 0;
    var failed = 0;
    onProgress?.call(0, ids.length);
    var group = <ChapterText>[];
    var tokens = 0;

    Future<void> send() async {
      if (group.isEmpty) return;
      final again = await _make(group, cancelToken);
      // Once more for those only, as a long answer can break anywhere.
      if (again.isNotEmpty && !(cancelToken?.isCancelled ?? false)) {
        failed += (await _make(again, cancelToken)).length;
      }
      done += group.length;
      group = [];
      tokens = 0;
      onProgress?.call(done, ids.length);
    }

    for (final id in ids) {
      if (cancelToken?.isCancelled ?? false) return failed;
      final chapter = await db.chapterText(id);
      if (chapter == null) {
        done++;
        continue;
      }
      final size = _tokensOf(chapter);
      if (tokens + size > maxTokensPerRequest) await send();
      group.add(chapter);
      tokens += size;
    }
    if (!(cancelToken?.isCancelled ?? false)) await send();
    return failed;
  }

  int _tokensOf(ChapterText chapter) => tokensFor(
    chapter.paragraphs.fold(0, (sum, p) => sum + (p.translation?.length ?? 0)),
    languages,
  );

  /// Makes and saves the summaries of [chapters]. Returns those that got no
  /// usable line.
  Future<List<ChapterText>> _make(
    List<ChapterText> chapters,
    CancelToken? cancel,
  ) async {
    final wanted = {
      for (final c in chapters) c.chapterId: SummaryText.linesFor(_tokensOf(c)),
    };
    final lines = wanted.values.fold(0, (sum, count) => sum + count);
    final answer = await model(
      systemPromptFor(languages),
      _prompt(chapters, wanted),
      // About 60 tokens a line, and room to think first.
      maxTokens: 8000 + lines * 60,
      cancelToken: cancel,
    );
    final failed = <ChapterText>[];
    for (final chapter in chapters) {
      final made = SummaryText.parse(
        SummaryText.linesOf(answer, chapter.number),
        rows: {
          for (final p in chapter.paragraphs)
            if (!p.isPicture) p.number: p.id,
        },
        wanted: wanted[chapter.chapterId]!,
      );
      if (made.isEmpty) {
        failed.add(chapter);
        continue;
      }
      await db.transaction(() async {
        // It may have been translated again or reset meanwhile, which
        // knows better.
        final now = await db.chapterText(chapter.chapterId);
        if (now == null || !now.isTranslated) return;
        final has = await db.summariesDao.linesOfChapter(chapter.chapterId);
        if (has.isNotEmpty && !has.any((l) => l.text.contains('\n- '))) return;
        await db.summariesDao.replace([for (final l in has) l.rowId], made);
      });
    }
    return failed;
  }

  static String _prompt(List<ChapterText> chapters, Map<int, int> wanted) {
    final out = StringBuffer();
    for (final chapter in chapters) {
      final count = wanted[chapter.chapterId]!;
      out.writeln(
        'Chapter ${chapter.number}: ${chapter.shownTitle} '
        '($count summary line${count == 1 ? '' : 's'})',
      );
      for (final p in chapter.paragraphs) {
        if (p.isPicture) continue;
        out.writeln('${p.number} ${p.translation!.replaceAll('\n', ' ')}');
      }
      out.writeln();
    }
    return out.toString().trimRight();
  }
}

/// A [SummaryModel] that asks [ai].
SummaryModel summaryModelFor(AIService ai) =>
    (
      String systemPrompt,
      String userPrompt, {
      required int maxTokens,
      CancelToken? cancelToken,
    }) async {
      List<Map<String, String>> messages(String request) => [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': request},
      ];
      if (ai.supportsToolCalls) {
        try {
          final args = await ai.generateWithToolCall(
            messages: messages(userPrompt),
            toolName: 'submit_summaries',
            toolDescription: 'Submit the summary lines of every chapter given.',
            inputSchema: {
              'type': 'object',
              'properties': {
                'summaries': SummaryText.schema(
                  'The lines of all chapters, in order.',
                ),
              },
              'required': ['summaries'],
              'additionalProperties': false,
            },
            maxTokens: maxTokens,
            cancelToken: cancelToken,
          );
          return summariesIn(args);
        } on ToolNotCalledException catch (e) {
          return summariesIn(jsonObjectIn(e.text));
        }
      }
      final text = await ai.generateCompletion(
        messages: messages(
          '$userPrompt\n\nAnswer with JSON only: '
          '{${SummaryText.example}}',
        ),
        maxTokens: maxTokens,
        temperature: 0.3,
        cancelToken: cancelToken,
      );
      return summariesIn(jsonObjectIn(text));
    };

/// The JSON object in [text], as well as it can be read; null for none.
Map<String, dynamic>? jsonObjectIn(String text) {
  final from = text.indexOf('{');
  final to = text.lastIndexOf('}');
  if (from < 0 || to < from) return null;
  final json = text.substring(from, to + 1);
  Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    final whole = JsonQuotes.decode(json);
    if (whole != null) return whole;
    try {
      decoded = repairJson(json);
    } catch (_) {
      // Not JSON at all: the chapters count as without an answer.
      return null;
    }
  }
  return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
}

/// The summaries in a decoded answer, also when the field around them is
/// missing.
Object? summariesIn(Map<String, dynamic>? answer) =>
    answer?['summaries'] ?? answer;
