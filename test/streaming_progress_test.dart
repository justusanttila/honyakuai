import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/batch_estimates.dart';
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
      const reply =
          'Here it is: "quoted" ```json\n{"pages": {"p0": "Yes."}}\n```';
      expect(count(reply), 4);
    });
  });

  group('BatchProgressEstimator', () {
    test('compares tokens written with tokens expected', () {
      // English: 0.23 tokens per character.
      final estimator = BatchProgressEstimator();
      expect(estimator.share(1000, 0), 0);
      // 2174 characters are about 500 tokens of the 1000 expected.
      expect(estimator.share(1000, 2174), closeTo(0.5, 0.001));
      expect(estimator.share(1000, 100000), BatchProgressEstimator.cap);
      expect(estimator.share(0, 500), 0);
    });

    test('uses the target language\'s tokens per character', () {
      final estimator = BatchProgressEstimator(tokensPerCharacter: 1.2);
      expect(estimator.share(1200, 500), closeTo(0.5, 1e-9));
    });

    test('learns from finished batches how far off the estimate is', () {
      final estimator = BatchProgressEstimator(tokensPerCharacter: 1)
        ..record(1000, 1100)
        ..record(1000, 1300);
      expect(estimator.ratio, closeTo(1.2, 1e-9));
      expect(estimator.share(1000, 600), closeTo(0.5, 1e-9));
      // A batch without a streamed answer teaches nothing.
      estimator.record(1000, 0);
      expect(estimator.ratio, closeTo(1.2, 1e-9));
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

  group('while the model thinks', () {
    test('the bar creeps in the first batch, and leaves room for the text', () {
      final estimator = BatchProgressEstimator();
      final early = estimator.waitingShare(1000, const Duration(seconds: 5));
      final later = estimator.waitingShare(1000, const Duration(seconds: 60));
      expect(early, greaterThan(0.01));
      expect(later, greaterThan(early));
      expect(
        estimator.waitingShare(1000, const Duration(hours: 1)),
        lessThanOrEqualTo(BatchProgressEstimator.waitingCap),
      );
    });

    test('text moves it on from where it stood, from the first piece', () {
      final estimator = BatchProgressEstimator();
      expect(estimator.shareAfterWaiting(0.25, 0.01), greaterThan(0.25));
      expect(
        estimator.shareAfterWaiting(0.25, 0.5),
        lessThan(estimator.shareAfterWaiting(0.25, 0.6)),
      );
      expect(
        estimator.shareAfterWaiting(0.25, BatchProgressEstimator.cap),
        closeTo(BatchProgressEstimator.cap, 1e-9),
      );
    });

    test('a provider that does not stream goes by time alone', () {
      final estimator = BatchProgressEstimator()
        ..recordDuration(1000, const Duration(seconds: 60))
        ..streams = false;
      expect(
        estimator.waitingShare(1000, const Duration(seconds: 45)),
        closeTo(0.75, 1e-9),
      );
    });
  });

  group('RunProgress', () {
    test('weighs each batch by the tokens it is expected to take', () {
      final progress = RunProgress([3, 4, 5])
        ..estimates = const BatchEstimates({3: 1000, 4: 3000, 5: 1000});
      expect(progress.percent(0), 0);

      progress.running = 3;
      expect(progress.expected, 1000);
      expect(progress.percent(0.5), closeTo(10, 1e-9));

      progress
        ..done.add(3)
        ..running = 4;
      expect(progress.percent(0), closeTo(20, 1e-9));
      // Halfway through the long batch is much further than halfway
      // through a short one.
      expect(progress.percent(0.5), closeTo(50, 1e-9));

      progress
        ..done.add(4)
        ..done.add(5);
      expect(progress.percent(0), 100);
    });

    test('counts batches until they are measured, and never goes back', () {
      final progress = RunProgress([0, 1, 2, 3])..running = 0;
      expect(progress.expected, 0);
      progress.done.addAll([0, 1]);
      progress.running = 2;
      expect(progress.percent(0), 50);

      // Measured: the two done batches were short, but the bar stays.
      progress.estimates = const BatchEstimates({
        0: 100,
        1: 100,
        2: 1000,
        3: 1000,
      });
      expect(progress.percent(0), 50);
      expect(progress.percent(0.95), closeTo(1150 / 2200 * 100, 1e-9));
    });

    test('a batch without text here counts as the average', () {
      const estimates = BatchEstimates({0: 1000, 2: 3000});
      expect(estimates.of(1), 2000);
      expect(estimates.total([0, 1, 2]), 6000);
      expect(BatchEstimates.empty.of(1), 0);
    });
  });
}
