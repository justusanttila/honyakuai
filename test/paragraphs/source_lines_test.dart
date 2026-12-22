import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/paragraphs/domain/source_lines.dart';

/// The lines of [html], as they are stored.
List<String> _lines(String html) => [
  for (final line in sourceLinesOf(html)) line.text,
];

void main() {
  test('half tags at the ends of a chapter an older version cut do not '
      'show', () {
    for (final (html, lines) in [
      ('p>彼は来た。</p>', ['彼は来た。']),
      ('an>彼は来た。</p>', ['彼は来た。']),
      ('pan id="L12">彼は来た。</span></p>', ['彼は来た。']),
      ('2">彼は来た。</span></p>', ['彼は来た。']),
      ('<p>彼は来た。</sp', ['彼は来た。']),
      ('<p>彼は来た。<br><span id="L1', ['彼は来た。']),
      ('<p>彼は来た。<', ['彼は来た。']),
      ('<p>彼は来た。<\n/p><p>雨。</p>', ['彼は来た。', '雨。']),
    ]) {
      expect(_lines(html), lines, reason: html);
    }
  });

  test('the novel\'s own angle brackets still show', () {
    expect(_lines('<p>&lt;火球&gt;を放つ。</p><p>&gt;引用</p><p>a &lt; b</p>'), [
      '<火球>を放つ。',
      '>引用',
      'a < b',
    ]);
  });

  test('skill names in 《 》 are kept in < >, and readings stay with their '
      'words', () {
    expect(_lines('<p>《火球》を<ruby>野中<rt>のなか</rt></ruby>が放つ。</p>'), [
      '<火球>を{野中|のなか}が放つ。',
    ]);
  });

  test('empty lines between scenes are kept as a break', () {
    expect(
      sourceLinesOf('<p>朝。</p><p><br></p><p><br></p><p><br></p><p>夜。</p>'),
      const [SourceLine('朝。'), SourceLine('夜。', gapBefore: true)],
    );
  });
}
