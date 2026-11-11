import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';

void main() {
  BatchDocument doc() => BatchDocument(
        batchIndex: 4,
        sourcePages: const ['一。\n\n二。\n\n三。', '{{IMG:0}}', '四。'],
        translatedPages: const ['One.\n\nTwo.\n\nThree.', null, 'Four.'],
      );

  test('paragraphs align source and translation, skipping preserved pages', () {
    final ps = doc().paragraphs;
    expect(ps.map((p) => p.alias), ['b4.1', 'b4.2', 'b4.3', 'b4.4']);
    expect(ps[1].source, '二。');
    expect(ps[1].translation, 'Two.');
    expect(ps[3].page, 2);
  });

  test('parseAlias reads b<batch>.<paragraph>', () {
    expect(BatchDocument.parseAlias('b12.3'), (12, 3));
    expect(BatchDocument.parseAlias('nope'), isNull);
  });

  test('replaceParagraphs keeps the page layout', () {
    final edited = doc().replaceParagraphs(2, 3, ['TWO.', 'THREE.']);
    expect(edited.translatedPages[0], 'One.\n\nTWO.\n\nTHREE.');
    expect(edited.translatedPages[1], isNull);
  });

  test('replaceParagraphs fills a short translation', () {
    final short = BatchDocument(
      batchIndex: 0,
      sourcePages: const ['一。\n二。'],
      translatedPages: const ['One.'],
    );
    expect(short.paragraphs.last.translation, isNull);
    final fixed = short.replaceParagraphs(2, 2, ['Two.']);
    expect(fixed.translatedPages.single, 'One.\nTwo.');
  });

  test('replaceParagraphs rejects misaligned edits', () {
    expect(() => doc().replaceParagraphs(3, 4, ['a', 'b']), throwsArgumentError);
    expect(() => doc().replaceParagraphs(1, 2, ['only one']), throwsArgumentError);
    expect(() => doc().replaceParagraphs(1, 1, ['a\nb']), throwsArgumentError);
    expect(() => doc().replaceParagraphs(9, 9, ['x']), throwsArgumentError);
  });

  test('encode and decode round trip, null kept for preserved pages', () {
    final d = doc();
    final back = BatchDocument.decode(
      batchIndex: 4,
      sourceJson: BatchDocument.encodePages(d.sourcePages),
      translatedJson: BatchDocument.encodePages(d.translatedPages),
    );
    expect(back.translatedPages, d.translatedPages);
  });
}
