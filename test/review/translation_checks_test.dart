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
}
