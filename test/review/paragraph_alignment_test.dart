import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_markers.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  const source =
      '『皆さぁ〜んっ！』誰もが予想していたメインMCではなく、綾香の掛け声と共に番組がスタートした。\n'
      '\n'
      '今回も番宣はなかった。\n'
      '\n'
      '視聴率は90パーセント台に乗っていた。';

  AlignedPage align(String answer, {int first = 1}) => ParagraphMarkers.align(
    source: source,
    answer: answer,
    page: 0,
    first: first,
    batchIndex: 2,
  );

  test('marks each paragraph with its batch number', () {
    expect(
      ParagraphMarkers.mark('一。\n\n二。', 4),
      '⟦4⟧ 一。\n\n⟦5⟧ 二。',
    );
  });

  test('a paragraph split over two lines stays with its source', () {
    // The case from the review screen: dialogue and narration of one
    // source paragraph came back as two lines.
    final page = align(
      '⟦1⟧ "Everyone~!"\n\nThe program began with Ayaka\'s call.\n\n'
      '⟦2⟧ There was no promotion this time.\n\n'
      '⟦3⟧ Ratings were in the 90s.',
    );
    expect(page.issues, isEmpty);
    final doc = BatchDocument(
      batchIndex: 2,
      sourcePages: const [source],
      translatedPages: [page.text],
    );
    final rows = doc.paragraphs;
    expect(rows, hasLength(3));
    expect(rows[0].translation, '"Everyone~!" The program began with Ayaka\'s call.');
    expect(rows[1].translation, 'There was no promotion this time.');
    expect(rows[2].translation, 'Ratings were in the 90s.');
  });

  test('a missing paragraph keeps its Japanese and is an error', () {
    final page = align(
      '⟦1⟧ "Everyone~!" The program began.\n\n⟦3⟧ Ratings were in the 90s.',
    );
    expect(page.issues.map((i) => i.code), ['paragraph_missing']);
    expect(page.issues.single.alias, 'b2.2');
    final lines = BatchDocument.contentLines(page.text);
    expect(lines, hasLength(3));
    expect(lines[1], '今回も番宣はなかった。');
    expect(lines[2], 'Ratings were in the 90s.');
  });

  test('markers from another page are an error', () {
    final page = align('⟦1⟧ A\n⟦2⟧ B\n⟦3⟧ C\n⟦4⟧ D');
    expect(page.issues.map((i) => i.code), ['paragraph_alignment']);
  });

  test('answers without markers are used only when the count matches', () {
    expect(align('A\n\nB\n\nC').issues, isEmpty);
    final shifted = align('A\n\nA2\n\nB\n\nC');
    expect(shifted.issues.single.code, 'paragraph_alignment');
  });

  test('a split paragraph in a finished batch no longer shifts the rest', () {
    final prepared = PreparedBatch.fromPages(const [
      '<p>一。</p><p>二。</p>',
      '<p>三。</p>',
    ]);
    expect(prepared.firstParagraph, [1, 3]);
    expect(prepared.pagesToSend['p1'], contains('⟦3⟧'));
    final output = TranslationEngine.finishBatch(
      prepared,
      batchIndex: 5,
      answer: {
        'pages': {
          'p0': '⟦1⟧ One,\nstill one.\n⟦2⟧ Two.',
          'p1': '⟦3⟧ Three.',
        },
        'glossary_entries': [],
      },
      relevantGlossary: const [],
    );
    expect(output.hasErrors, isFalse);
    final rows = output.document.paragraphs;
    expect(rows.map((p) => p.translation), [
      'One, still one.',
      'Two.',
      'Three.',
    ]);
    expect(rows.map((p) => p.alias), ['b5.1', 'b5.2', 'b5.3']);
  });

  test('a stored shifted page is checked for glossary terms as a whole', () {
    final doc = BatchDocument(
      batchIndex: 2,
      sourcePages: const ['綾香が叫んだ。そして番組が始まった。\n沙耶は笑った。'],
      // Split in two, so "Saya" sits next to the wrong source line.
      translatedPages: const ['Ayaka shouted.\nThe show began.\nSaya laughed.'],
    );
    final issues = TranslationChecks.run(
      doc,
      glossary: [
        GlossaryEntry(term: '綾香', preferredEnglish: 'Ayaka'),
        GlossaryEntry(term: '沙耶', preferredEnglish: 'Saya'),
      ],
    );
    expect(issues.map((i) => i.code), ['paragraph_count']);
  });
}
