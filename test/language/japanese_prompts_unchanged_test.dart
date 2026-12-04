import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/services/translation_prompts.dart';
import 'package:honyakuai/features/translation/domain/services/translation_tools.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

/// Japanese into English must read word for word as before other languages
/// existed: the stored translation sessions are served from the provider's
/// prompt cache, and the results were tuned on these prompts. The fixtures
/// were written from main before the change.
void main() {
  const ja = LanguagePair.japaneseToEnglish;
  String fixture(String name) =>
      File('test/language/fixtures/$name.txt').readAsStringSync();
  final glossary = [
    GlossaryEntry(
      term: '東城・刃更',
      preferredEnglish: 'Basara Toujou',
      notes: 'male',
    ),
  ];

  test('session prompt and tool', () {
    expect(sessionSystemPromptFor(ja), fixture('session_system'));
    expect(
      jsonEncode(sessionSubmitToolFor(ja).toJson()),
      fixture('session_tool'),
    );
  });

  test('batch prompts and tools', () {
    expect(
      TranslationEngine.buildMarkdownSystemPrompt(
        glossary: glossary,
        overallSummary: 'S',
        priorChapterSummaries: const ['a'],
        isMultiPage: false,
        chapterTitles: const ['T'],
        languages: ja,
      ),
      fixture('markdown_single'),
    );
    expect(
      TranslationEngine.buildMarkdownSystemPrompt(
        glossary: glossary,
        overallSummary: '',
        priorChapterSummaries: const [],
        isMultiPage: true,
        languages: ja,
      ),
      fixture('markdown_multi'),
    );
    expect(
      jsonEncode(
        buildSubmitTranslationTool(
          isMultiPage: true,
          pageKeys: ['p0'],
          languages: ja,
        ).definition.toJson(),
      ),
      fixture('tool_translation'),
    );
  });

  test('metadata and titles', () {
    expect(TranslationPrompts.metadataTemplate(ja), fixture('metadata_template'));
    expect(TranslationPrompts.chapterTitle(ja), fixture('chapter_title'));
    expect(
      jsonEncode(submitMetadataToolFor(ja).definition.toJson()),
      fixture('tool_metadata'),
    );
    expect(
      BookDetailsService.detailsPrompt('T', 'syn', ['a', 'b'], languages: ja),
      fixture('details'),
    );
  });

  test('review prompts', () {
    expect(PassageRetranslator.systemPromptFor(ja), fixture('retranslator_system'));
    expect(PassageExplainer.systemPromptFor(ja), fixture('explainer_system'));
    expect(editorSystemPromptFor(ja), fixture('editor_system'));
  });
}
