import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';
import 'package:honyakuai/features/translation/domain/request/translation_request.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

import 'texts.dart';

/// A request for all of [chapters], each on a page of its own.
TranslationRequest requestFor(List<ChapterText> chapters) =>
    TranslationRequest([
      for (final chapter in chapters)
        RequestPart(chapter: chapter, paragraphs: chapter.paragraphs),
    ]);

/// A request for chapters with these lines of the original, one list each.
TranslationRequest requestOf(List<List<String>> chapters) => requestFor([
  for (final (i, lines) in chapters.indexed)
    textOf(
      [for (final line in lines) (line, null)],
      chapterIndex: i,
      firstId: i * 100 + 1,
    ),
]);

/// What [request] comes to when the model gives [answers], one after the
/// other, each for what was still open.
RequestOutput answered(
  TranslationRequest request,
  List<Map<String, dynamic>> answers, {
  List<GlossaryEntry> glossary = const [],
  List<ChapterParagraph> earlier = const [],
  String? stopReason,
}) {
  final progress = RequestProgress(
    request,
    glossary: glossary,
    earlier: earlier,
  );
  for (final answer in answers) {
    progress.add(answer, asked: progress.open, stopReason: stopReason);
  }
  return progress.finish();
}
