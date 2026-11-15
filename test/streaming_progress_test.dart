import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/streaming_progress.dart';

int count(String json, {int pieceSize = 1}) {
  final counter = TranslatedTextCounter();
  for (var i = 0; i < json.length; i += pieceSize) {
    final end = i + pieceSize > json.length ? json.length : i + pieceSize;
    counter.add(json.substring(i, end));
  }
  return counter.characters;
}

void main() {
  group('TranslatedTextCounter', () {
    test('counts page text, not glossary entries', () {
      final json = jsonEncode({
        'pages': {'p0': 'He drew his sword.', 'p1': 'Night fell.'},
        'glossary_entries': [
          {'term': '刃更', 'preferred_en': 'Basara', 'notes': 'male'},
        ],
      });
      final expected = 'He drew his sword.'.length + 'Night fell.'.length;
      expect(count(json), expected);
      expect(count(json, pieceSize: 7), expected);
      expect(count(json, pieceSize: json.length), expected);
    });

    test('glossary first still does not count', () {
      const json =
          '{"glossary_entries": [{"term": "a", "preferred_en": "content", '
          '"notes": null}], "content": "Hello."}';
      expect(count(json), 'Hello.'.length);
    });

    test('escapes count as one character', () {
      final json = jsonEncode({
        'content': '"Hi," she said.\nThen\tleft é \\ end',
        'glossary_entries': [],
      });
      expect(count(json), '"Hi," she said.\nThen\tleft é \\ end'.length);
      expect(count(r'{"content": "café"}'), 4);
    });

    test('metadata does not count', () {
      final json = jsonEncode({
        'title': 'The Long Night',
        'author': 'Someone',
        'chapter_titles': {'1': 'Start'},
      });
      expect(count(json), 0);
    });

    test('text before the JSON does not count', () {
      const reply = 'Here it is: "quoted" ```json\n{"pages": {"p0": "Yes."}}\n```';
      expect(count(reply), 4);
    });
  });

  test('source characters leave out tags, furigana and whitespace', () {
    expect(
      sourceTextCharacters(
        '<p><ruby>刃更<rp>(</rp><rt>ばさら</rt><rp>)</rp></ruby>は剣を抜いた。</p>\n'
        '<p>&amp;「はい」</p>',
      ),
      '刃更は剣を抜いた。'.length + '_「はい」'.length,
    );
  });

  group('BatchProgressEstimator', () {
    test('caps below the end of the batch', () {
      final estimator = BatchProgressEstimator();
      expect(estimator.share(1000, 0), 0);
      expect(estimator.share(1000, 1250), closeTo(0.5, 1e-9));
      expect(estimator.share(1000, 100000), BatchProgressEstimator.cap);
      expect(estimator.share(0, 500), 0);
    });

    test('learns the ratio from finished batches', () {
      final estimator = BatchProgressEstimator()
        ..record(1000, 3000)
        ..record(1000, 3400);
      expect(estimator.ratio, closeTo(3.2, 1e-9));
      expect(estimator.share(1000, 1600), closeTo(0.5, 1e-9));
      // A batch without a streamed answer teaches nothing.
      estimator.record(1000, 0);
      expect(estimator.ratio, closeTo(3.2, 1e-9));
    });

    test('moves by time once a batch has shown how long one takes', () {
      final estimator = BatchProgressEstimator();
      // Nothing to go by before the first batch finishes.
      expect(estimator.timeShare(1000, const Duration(seconds: 30)), 0);

      estimator.recordDuration(1000, const Duration(seconds: 60));
      expect(estimator.knowsDuration, isTrue);
      expect(
        estimator.timeShare(2000, const Duration(seconds: 30)),
        closeTo(0.25, 1e-9),
      );
      expect(
        estimator.timeShare(1000, const Duration(minutes: 10)),
        BatchProgressEstimator.cap,
      );
    });
  });
}
