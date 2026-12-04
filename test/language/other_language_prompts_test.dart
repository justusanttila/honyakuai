import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/translation/domain/services/translation_prompts.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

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

  test('metadata, review and explain prompts name the languages', () {
    expect(TranslationPrompts.metadataTemplate(koEn), contains('Korean'));
    expect(PassageRetranslator.systemPromptFor(koEn), contains('Korean'));
    expect(
      PassageRetranslator.systemPromptFor(koEn),
      isNot(contains('Japanese')),
    );
    expect(PassageExplainer.systemPromptFor(esDe), contains('Spanish'));
    final editor = editorSystemPromptFor(koEn);
    expect(editor, contains('Korean'));
    expect(editor, isNot(contains('Japanese')));
    expect(editor, isNot(contains('-tachi')));
  });

  test('checks find Korean left in an English translation', () {
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: const ['그는 웃었다.\n안녕하세요, 여러분.'],
      translatedPages: const ['He laughed.\n안녕하세요, everyone.'],
    );
    final issues = TranslationChecks.run(doc, languages: koEn);
    final leftover = issues.where((i) => i.code == 'leftover_japanese');
    expect(leftover, hasLength(1));
    expect(leftover.single.message, contains('Korean'));
    expect(leftover.single.quote, '안녕하세요');
  });

  test('Spanish into English has no script check but keeps the rest', () {
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: const ['Hola.'],
      translatedPages: const ['Hola.'],
    );
    final issues = TranslationChecks.run(
      doc,
      languages: LanguagePair.of('es', 'en'),
    );
    expect(issues.where((i) => i.code == 'leftover_japanese'), isEmpty);
  });

  test('length check scales with the languages', () {
    final source = List.filled(40, 'El caballero miró el castillo.').join(' ');
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: [source],
      translatedPages: [
        List.filled(40, 'The knight looked at the castle.').join(' '),
      ],
    );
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
