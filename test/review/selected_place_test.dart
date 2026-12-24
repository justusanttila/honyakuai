import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/selected_place.dart';

void main() {
  test('words that come up once need no telling', () {
    expect(SelectedPlace.of('The king came.', 4, 8), isNull);
    // Nor does a selection of nothing.
    expect(SelectedPlace.of('a  a', 1, 3), isNull);
  });

  test('marks the ones that were selected', () {
    const text = 'He knew that he was late, but he came.';
    final at = text.indexOf('he', text.indexOf('late'));
    final place = SelectedPlace.of(text, at, at + 3)!;
    expect(place.marked, 'He knew that he was late, but ⟪he⟫ came.');
    expect(place.indexIn(text, 'he'), at);
    // The same line with its emphasis marks.
    const raw = 'He *knew* that he was late, but he came.';
    expect(place.indexIn(raw, 'he'), raw.lastIndexOf('he'));
    expect(place.indexIn('Gone.', 'he'), -1);
  });

  test('of a long paragraph only what is around them goes along', () {
    final text = '${'彼は来た。' * 60}彼は去った。${'彼は来た。' * 60}';
    final at = text.indexOf('去') - 2;
    final place = SelectedPlace.of(text, at, at + 1)!;
    expect(place.marked, contains('彼は来た。⟪彼⟫は去った。'));
    expect(place.marked, startsWith('…'));
    expect(place.marked, endsWith('…'));
    expect(place.marked.length, lessThan(180));
  });
}
