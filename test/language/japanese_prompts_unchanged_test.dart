import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/services/translation_prompts.dart';
import 'package:honyakuai/features/translation/domain/services/translation_tools.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

/// The Japanese into English prompts, word for word: other languages and
/// refactorings must not change them by accident, since the results were
/// tuned on them. Change a fixture together with its prompt when a change is
/// meant.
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
      jsonEncode(submitTranslationToolFor(ja).definition.toJson()),
      fixture('session_tool'),
    );
  });

  test('the prompt of a request sent on its own', () {
    expect(
      TranslationEngine.buildSystemPrompt(
        glossary: glossary,
        chapterTitles: const ['T'],
        languages: ja,
      ),
      fixture('request_system'),
    );
  });

  test('metadata and titles', () {
    expect(
      TranslationPrompts.metadataTemplate(ja),
      fixture('metadata_template'),
    );
    expect(TranslationPrompts.chapterTitle(ja), fixture('chapter_title'));
    expect(
      jsonEncode(submitMetadataToolFor(ja).definition.toJson()),
      fixture('tool_metadata'),
    );
  });

  test('review prompts', () {
    expect(
      PassageRetranslator.systemPromptFor(ja),
      fixture('retranslator_system'),
    );
    expect(PassageExplainer.systemPromptFor(ja), fixture('explainer_system'));
    expect(
      PassageExplainer.followUpPromptFor(ja),
      fixture('explainer_follow_up'),
    );
    expect(editorSystemPromptFor(ja), fixture('editor_system'));
  });
}
