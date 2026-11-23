import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

void main() {
  List<String> codes(List<TranslationIssue> issues) => issues.map((i) => i.code).toList();

  test('a clean batch has no issues', () {
    final doc = BatchDocument(
      batchIndex: 0,
      sourcePages: const ['こんにちは。'],
      translatedPages: const ['Hello.'],
    );
    expect(TranslationChecks.run(doc), isEmpty);
  });

  test('flags truncation, missing pages and lost images as errors', () {
    final doc = BatchDocument(
      batchIndex: 0,
      sourcePages: const ['一。{{IMG:0}}', '二。'],
      translatedPages: const ['One.', ''],
    );
    final issues = TranslationChecks.run(doc, stopReason: 'max_tokens');
    expect(codes(issues), containsAll(['truncated', 'missing_page', 'image_placeholder']));
    expect(ReviewStatus.fromIssues(issues), ReviewStatus.failed);
  });

  test('flags leftover Japanese with the paragraph alias', () {
    final doc = BatchDocument(
      batchIndex: 2,
      sourcePages: const ['一。\n二。'],
      translatedPages: const ['One.\nShe said 大丈夫.'],
    );
    final issue = TranslationChecks.run(doc).firstWhere((i) => i.code == 'leftover_japanese');
    expect(issue.alias, 'b2.2');
    expect(issue.quote, contains('大丈夫'));
    expect(issue.severity, IssueSeverity.warning);
  });

  test('flags a broken character the provider sent', () {
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: const ['一。\n待って――それは違う。'],
      translatedPages: const ['One.\nWait\uFFFD that is not right.'],
    );
    final issue = TranslationChecks.run(doc).firstWhere((i) => i.code == 'broken_character');
    expect(issue.alias, 'b1.2');
    expect(issue.quote, 'Wait\uFFFD that is not right.');
    expect(issue.severity, IssueSeverity.warning);
  });

  test('a paragraph left in Japanese is an error', () {
    final doc = BatchDocument(
      batchIndex: 2,
      sourcePages: const ['一。\n彼女は静かに窓の外を眺めていた。'],
      translatedPages: const ['One.\n彼女は静かに窓の外を眺めていた。'],
    );
    final issue = TranslationChecks.run(doc).firstWhere((i) => i.code == 'leftover_japanese');
    expect(issue.alias, 'b2.2');
    expect(issue.severity, IssueSeverity.error);
  });

  test('a page that lost most of its text is an error', () {
    final source = 'あ' * 200;
    final doc = BatchDocument(
      batchIndex: 0,
      sourcePages: [source],
      translatedPages: const ['Ah, ah, ah.'],
    );
    final issue = TranslationChecks.run(doc).firstWhere((i) => i.code == 'too_short');
    expect(issue.severity, IssueSeverity.error);
  });

  test('flags a glossary term whose English is missing', () {
    final doc = BatchDocument(
      batchIndex: 0,
      sourcePages: const ['刃更は笑った。'],
      translatedPages: const ['Blade laughed.'],
    );
    final issues = TranslationChecks.run(
      doc,
      glossary: [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')],
    );
    expect(codes(issues), contains('glossary'));
  });

  test('merge keeps review issues and replaces check issues', () {
    const review = TranslationIssue(
      code: 'tone',
      severity: IssueSeverity.info,
      origin: IssueOrigin.review,
      message: 'Too formal',
    );
    const oldCheck = TranslationIssue(
      code: 'leftover_japanese',
      severity: IssueSeverity.warning,
      message: 'old',
    );
    final merged = TranslationChecks.merge([review, oldCheck], const []);
    expect(merged, [review]);
  });

  group('glossary terms inside longer words', () {
    test('a katakana term inside a longer katakana word is not a match', () {
      expect(TranslationChecks.containsTerm('リンゴを食べた。', 'リン'), isFalse);
      expect(TranslationChecks.containsTerm('ベルリンへ行く。', 'リン'), isFalse);
      expect(TranslationChecks.containsTerm('リーンと鳴る。', 'リン'), isFalse);
      expect(TranslationChecks.containsTerm('リンは笑った。', 'リン'), isTrue);
      expect(TranslationChecks.containsTerm('「リン！」', 'リン'), isTrue);
      expect(TranslationChecks.containsTerm('アリス・リンだ。', 'リン'), isTrue);
      // A later stand-alone use still counts.
      expect(TranslationChecks.containsTerm('リンゴとリンが。', 'リン'), isTrue);
    });

    test('a kanji term inside a compound is not a match, but honorifics are fine', () {
      expect(TranslationChecks.containsTerm('雪崩が起きた。', '雪'), isFalse);
      expect(TranslationChecks.containsTerm('大雪だ。', '雪'), isFalse);
      expect(TranslationChecks.containsTerm('雪が来た。', '雪'), isTrue);
      expect(TranslationChecks.containsTerm('刃更様が来た。', '刃更'), isTrue);
      expect(TranslationChecks.containsTerm('刃更達は行く。', '刃更'), isTrue);
    });

    test('the batch check skips embedded terms', () {
      final doc = BatchDocument(
        batchIndex: 0,
        sourcePages: const ['リンゴを食べた。\nリンは笑った。'],
        translatedPages: const ['I ate an apple.\nShe laughed.'],
      );
      final issues = TranslationChecks.run(
        doc,
        glossary: [GlossaryEntry(term: 'リン', preferredEnglish: 'Rin')],
      ).where((i) => i.code == 'glossary').toList();
      expect(issues.map((i) => i.alias), ['b0.2']);
    });
  });

  test('an ignored check issue stays away when the checks run again', () {
    final doc = BatchDocument(
      batchIndex: 0,
      sourcePages: const ['リンは笑った。'],
      translatedPages: const ['She laughed.'],
    );
    final glossary = [GlossaryEntry(term: 'リン', preferredEnglish: 'Rin')];
    final first = TranslationChecks.run(doc, glossary: glossary);
    final flag = first.singleWhere((i) => i.code == 'glossary');
    final stored = [TranslationIssue.ignoring(flag)];
    final again = TranslationChecks.merge(
      stored,
      TranslationChecks.run(doc, glossary: glossary),
    );
    expect(TranslationIssue.visible(again), isEmpty);
    expect(again.single.isIgnoreMarker, isTrue);
    expect(ReviewStatus.fromIssues(again), ReviewStatus.clean);
  });
}
