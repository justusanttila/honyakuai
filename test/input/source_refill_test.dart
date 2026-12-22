import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/web_novel_source_refill.dart';

void main() {
  List<int>? places(List<(int, String)> stored, List<String> lines) =>
      WebNovelSourceRefill.placesIn(
        [for (final (_, text) in stored) text],
        lines,
        at: [for (final (place, _) in stored) place],
      );

  test('translated lines keep their places among the ones that come from '
      'the site', () {
    expect(places([(1, '二'), (3, '四')], ['一', '二', '三', '四']), [1, 3]);
  });

  test('a line the text has twice stays where it was', () {
    expect(places([(2, '……')], ['……', '「え」', '……']), [2]);
    // The author put a line in front since.
    expect(places([(1, 'あ'), (3, '……')], ['序', '……', 'あ', '「え」', '……']), [
      2,
      4,
    ]);
  });

  test('readings and spacing don\'t count', () {
    expect(places([(0, '　{野中|のなか}が来た。')], ['野中が来た。']), [0]);
  });

  test('a line the author rewrote is not guessed at', () {
    expect(places([(0, '一'), (1, '二')], ['一', '弐']), isNull);
  });
}
