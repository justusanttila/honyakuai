import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/core/language/story_talk.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_search_agent.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/translation_stance.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/translation/domain/services/translation_prompts.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

import '../helpers/texts.dart';

void main() {
  final koEn = LanguagePair.of('ko', 'en');
  final esDe = LanguagePair.of('es', 'de');
  final jaDe = LanguagePair.of('ja', 'de');

  test('Korean gets the generic prompt with its own rules', () {
    final prompt = sessionSystemPromptFor(koEn);
    expect(prompt, contains('English translator of Korean'));
    expect(prompt, contains('-nim'));
    expect(prompt, contains('from Korean to English'));
    expect(prompt, isNot(contains('Japanese')));
    expect(prompt, isNot(contains('-tachi')));
    expect(prompt, contains('⟦12+13⟧'));
  });

  test('any language pair is named, with no special rules needed', () {
    final prompt = sessionSystemPromptFor(esDe);
    expect(prompt, contains('German translator of Spanish'));
    expect(prompt, contains('gender-neutral'));
    expect(prompt, isNot(contains('Japanese')));
    expect(prompt, isNot(contains('English')));
  });

  test('Japanese into another language keeps the Japanese rules', () {
    final prompt = sessionSystemPromptFor(jaDe);
    expect(prompt, contains('German translator of Japanese'));
    expect(prompt, contains('-tachi'));
    expect(prompt, isNot(contains('English')));
  });

  test('brackets around skills follow the original in every language', () {
    for (final pair in [koEn, esDe, jaDe, LanguagePair.japaneseToEnglish]) {
      for (final prompt in [
        sessionSystemPromptFor(pair),
        PassageRetranslator.systemPromptFor(pair),
        editorSystemPromptFor(pair),
      ]) {
        expect(prompt, contains('add none where it has none'));
        expect(prompt, isNot(contains('enclosed in <>')));
      }
    }
  });

  test('metadata, review and explain prompts name the languages', () {
    expect(TranslationPrompts.metadataTemplate(koEn), contains('Korean'));
    expect(PassageRetranslator.systemPromptFor(koEn), contains('Korean'));
    expect(
      PassageRetranslator.systemPromptFor(koEn),
      isNot(contains('Japanese')),
    );
    for (final prompt in [
      PassageExplainer.systemPromptFor(esDe),
      PassageExplainer.followUpPromptFor(esDe),
    ]) {
      expect(prompt, contains('from Spanish to German'));
      expect(prompt, isNot(contains('Japanese')));
      expect(prompt, isNot(contains('English')));
      expect(prompt, contains('(with a literal meaning)'));
    }
    final editor = editorSystemPromptFor(koEn);
    expect(editor, contains('Korean'));
    expect(editor, isNot(contains('Japanese')));
    expect(editor, isNot(contains('-tachi')));
  });

  test('no chat takes the translation for its own work', () {
    for (final pair in [LanguagePair.japaneseToEnglish, koEn, esDe]) {
      final stance = translationStance
          .replaceAll('Japanese', pair.source.name)
          .replaceAll('English', pair.target.name);
      for (final prompt in [
        PassageExplainer.systemPromptFor(pair),
        PassageExplainer.conversationPromptFor(pair),
        PassageExplainer.followUpPromptFor(pair),
        editorSystemPromptFor(pair),
      ]) {
        expect(prompt, contains(stance));
        expect(prompt, isNot(contains('You made this translation')));
      }
    }
  });

  test('every chat about a book keeps the reader out of the story', () {
    for (final pair in [LanguagePair.japaneseToEnglish, koEn, esDe]) {
      for (final prompt in [
        PassageExplainer.systemPromptFor(pair),
        PassageExplainer.conversationPromptFor(pair),
        PassageExplainer.followUpPromptFor(pair),
        PassageExplainer.untranslatedPromptFor(pair),
        editorSystemPromptFor(pair),
        NovelSearchAgent.systemPrompt,
      ]) {
        expect(prompt, contains(readerOutsideStoryRule));
      }
    }
  });

  test('checks find Korean left in an English translation', () {
    final doc = paired(
      '그는 웃었다.\n안녕하세요, 여러분.',
      'He laughed.\n안녕하세요, everyone.',
    ).paragraphs;
    final issues = TranslationChecks.run(doc, languages: koEn);
    final leftover = issues.where((i) => i.code == 'leftover_japanese');
    expect(leftover, hasLength(1));
    expect(leftover.single.message, contains('Korean'));
    expect(leftover.single.quote, '안녕하세요');
  });

  test('Spanish into English has no script check but keeps the rest', () {
    final doc = paired('Hola.', 'Hola.').paragraphs;
    final issues = TranslationChecks.run(
      doc,
      languages: LanguagePair.of('es', 'en'),
    );
    expect(issues.where((i) => i.code == 'leftover_japanese'), isEmpty);
  });

  test('length check scales with the languages', () {
    final source = List.filled(40, 'El caballero miró el castillo.').join(' ');
    final doc = paired(
      source,
      List.filled(40, 'The knight looked at the castle.').join(' '),
    ).paragraphs;
    final issues = TranslationChecks.run(
      doc,
      languages: LanguagePair.of('es', 'en'),
    );
    expect(
      issues.where((i) => i.code == 'too_short' || i.code == 'too_long'),
      isEmpty,
    );
  });
}
