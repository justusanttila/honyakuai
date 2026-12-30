import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/spoken_change.dart';

EditPreview edit(Map<String, (String, String)> rows) => EditPreview(
  title: 'Edit',
  rows: [
    for (final MapEntry(key: alias, value: (before, after)) in rows.entries)
      (alias: alias, source: '文', before: before, after: after),
  ],
);

void main() {
  List<String>? read(List<EditPreview> previews) =>
      SpokenChange.read(previews, near: {'c1.1', 'c1.2', 'c1.3', 'c1.4'});
  String? one(String before, String after) => read([
    edit({'c1.1': (before, after)}),
  ])?.single;

  const long =
      'The road was long and nobody spoke. “I won’t go,” said Angelica. '
      'The rain went on until the evening.';

  test('only the sentence that changes is read, not its paragraph', () {
    expect(
      one(long, long.replaceFirst('Angelica', 'Haruka')),
      '“Angelica” becomes “Haruka”:\n“I won’t go,” said Haruka.',
    );
    expect(
      one(
        long,
        long.replaceFirst('“I won’t go,” said', 'She would not go, thought'),
      ),
      'The line becomes:\nShe would not go, thought Angelica.',
    );
  });

  test('sentences that come and go', () {
    expect(
      one(long, long.replaceFirst(' The rain went on until the evening.', '')),
      'This is taken out:\nThe rain went on until the evening.',
    );
    expect(
      one('He left.', 'He left. It rained.'),
      'This is added:\nIt rained.',
    );
    // One sentence made two.
    expect(
      one('He left and it rained. Good.', 'He left. It rained. Good.'),
      'The line becomes:\nHe left. It rained.',
    );
  });

  test('marks and pictures aren’t read', () {
    expect(
      one('{{IMG:2}}*He* left\nearly.', '{{IMG:2}}*She* left\nearly.'),
      '“He” becomes “She”:\nShe left early.',
    );
  });

  test('three changes can be told by ear, and no more', () {
    const he = 'He ran. He fell. He cried. He slept.';
    expect(
      one(he, 'She ran. She fell. She cried. He slept.')?.split('\n'),
      hasLength(6),
    );
    expect(one(he, 'She ran. She fell. She cried. She slept.'), isNull);
    final each = [
      for (final n in [1, 2, 3, 4]) edit({'c1.$n': ('He ran.', 'She ran.')}),
    ];
    expect(read(each.take(3).toList()), hasLength(3));
    expect(read(each), isNull);
  });

  test('what is better looked at isn’t read', () {
    // Far from what is listened to.
    expect(
      read([
        edit({'c9.1': ('He ran.', 'She ran.')}),
      ]),
      isNull,
    );
    // Too long.
    final words = List.filled(60, 'word').join(' ');
    expect(one('He $words.', 'She $words.'), isNull);
    // Written anew.
    expect(
      one('It was. It is. It goes.', 'Nothing. No one here. Not a thing. Why?'),
      isNull,
    );
    // A comma can't be heard, nor can italics.
    expect(one('Well then he ran.', 'Well, then he ran.'), isNull);
    expect(one('He ran.', '*He* ran.'), isNull);
    // Not text of the book, and a missing translation.
    expect(read([const EditPreview(title: 'Glossary', rows: [])]), isNull);
    expect(one('', 'He ran.'), isNull);
  });

  test('a summary that is corrected along with it is mentioned', () {
    expect(
      read([
        edit({
          'c1.1': ('He ran.', 'She ran.'),
          '${summaryRowPrefix}c1.1': ('A man runs.', 'A woman runs.'),
        }),
      ])?.single,
      '“He” becomes “She”:\nShe ran.\nThe summary changes to match.',
    );
  });
}
