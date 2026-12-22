import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/added_paragraphs.dart';
import 'package:honyakuai/features/review/domain/paragraph_mentions.dart';

void main() {
  /// The links made in [text], as (what is shown, chapter index, from, to).
  List<(String, int, int, int)> links(String text) => [
    for (final m in RegExp(
      r'\[([^\]]*)\]\((paragraph:[^)]*)\)',
    ).allMatches(ParagraphMentions.link(text)))
      if (ParagraphMentions.target(m.group(2)) case final span?)
        (m.group(1)!, span.chapterIndex, span.from, span.to),
  ];

  test('paragraphs become links however they are written', () {
    expect(links('In c12.3, she lies (c12.4).'), [
      ('c12.3', 11, 3, 3),
      ('c12.4', 11, 4, 4),
    ]);
    expect(links('**c1.2** and `c1.3`.'), [
      ('c1.2', 0, 2, 2),
      ('`c1.3`', 0, 3, 3),
    ]);
  });

  test('a stretch of paragraphs is one link', () {
    expect(links('c1.2–c1.5, c1.7-9 and c2.1 – c2.3'), [
      ('c1.2–c1.5', 0, 2, 5),
      ('c1.7-9', 0, 7, 9),
      ('c2.1 – c2.3', 1, 1, 3),
    ]);
    // One that ends in another chapter shows where it starts.
    expect(links('c1.2–c2.5').single, ('c1.2–c2.5', 0, 2, 2));
    expect(links('c1.2 - 5 lines'), [('c1.2', 0, 2, 2)]);
  });

  test('links, addresses, code and other words stay as they are', () {
    for (final text in [
      '[see c1.2](https://example.com)',
      'https://example.com/c1.2',
      '```\nc1.2\n```',
      '`read c1.2 again`',
      'abc1.2 and c1.2.3',
      'Version 1.2',
    ]) {
      expect(ParagraphMentions.link(text), text);
    }
    expect(ParagraphMentions.target('https://example.com'), isNull);
  });

  test('the words selected in added paragraphs are read back', () {
    final block = AddedParagraphsBlock.wrap(
      ['c1.2', 'c1.3'],
      'c1.2\nJapanese: 一。\nEnglish: One.\n'
      'c1.3\nJapanese: 二です。\nEnglish: Two.\nSelected in it: "二"',
    );
    expect(AddedParagraphsBlock.wordsIn('${block}Why?'), {'c1.3': '二'});
    expect(AddedParagraphsBlock.wordsIn('Why?'), isEmpty);
  });
}
