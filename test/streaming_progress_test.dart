import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/streaming_progress.dart';

Set<int> finished(String json, {int pieceSize = 1}) {
  final counter = TranslatedParagraphCounter();
  for (var i = 0; i < json.length; i += pieceSize) {
    final end = i + pieceSize > json.length ? json.length : i + pieceSize;
    counter.add(json.substring(i, end));
  }
  return counter.finished;
}

void main() {
  group('TranslatedParagraphCounter', () {
    test('a paragraph is finished when the next number comes', () {
      final counter = TranslatedParagraphCounter()
        ..add('{"pages": {"p0": "⟦1⟧ He drew');
      expect(counter.finished, isEmpty);
      counter.add(r' his sword.\n⟦2');
      expect(counter.finished, isEmpty);
      counter.add('⟧ Night');
      expect(counter.finished, {1});
      counter.add(' fell."');
      expect(counter.finished, {1, 2});
      counter.add(', "p1": "⟦3⟧ Dawn."}, "glossary_entries": []}');
      expect(counter.finished, {1, 2, 3});
    });

    test('counts the pages in pieces of any size, not the glossary', () {
      final json = jsonEncode({
        'glossary_entries': [
          {'term': '⟦8⟧', 'preferred_en': 'content', 'notes': '⟦9⟧ male'},
        ],
        'pages': {'p0': '⟦1⟧ "One."\n⟦2⟧ [Two]', 'p1': '⟦3⟧ Three.'},
        'summaries': {'1': '⟦7⟧ They count.'},
      });
      for (final size in [1, 7, json.length]) {
        expect(finished(json, pieceSize: size), {1, 2, 3}, reason: '$size');
      }
    });

    test('joined paragraphs count each', () {
      expect(finished(r'{"content": "⟦1+2⟧ One.\n⟦3⟧ Two."}'), {1, 2, 3});
    });

    test('reads markers written as escapes or in brackets', () {
      expect(
        finished(r'{"pages": {"p0": "\u27e61\u27e7 Caf\u00e9.\n[[2]] Tea."}}'),
        {1, 2},
      );
    });

    test('a page written twice counts once', () {
      expect(finished(r'{"content": "⟦1⟧ A.\n⟦2⟧ B.\n⟦1⟧ A.\n⟦2⟧ B."}'), {
        1,
        2,
      });
    });

    test('without numbers each line is a paragraph', () {
      expect(finished(r'{"pages": {"p0": "One.\n\nTwo.", "p1": "Three."}}'), {
        1,
        2,
        3,
      });
      // A remark before the first number is none.
      expect(finished(r'{"content": "Here:\nNow:\n⟦5⟧ One."}'), {5});
    });

    test('titles and text before the JSON do not count', () {
      expect(
        finished('{"title": "⟦1⟧ Night", "titles": {"1": "Start"}}'),
        isEmpty,
      );
      expect(
        finished('Here: "⟦4⟧" ```json\n{"pages": {"p0": "⟦1⟧ Yes."}}\n```'),
        {1},
      );
    });
  });

  group('BatchTimeEstimator', () {
    const minute = Duration(minutes: 1);

    test('moves the bar by time for a provider that sends all at once', () {
      final estimator = BatchTimeEstimator();
      expect(estimator.share(40, minute), 0);

      estimator.record(40, minute);
      expect(estimator.share(80, const Duration(seconds: 30)), 0.25);
      expect(
        estimator.share(40, const Duration(minutes: 9)),
        BatchTimeEstimator.cap,
      );
    });

    test('leaves the bar to the paragraphs where they stream', () {
      final estimator = BatchTimeEstimator()
        ..record(40, minute, arriving: const Duration(seconds: 20));
      expect(estimator.share(40, minute), 0);
      // A short batch comes at once from any provider.
      estimator.record(2, minute);
      expect(estimator.share(40, minute), 0);
    });
  });

  group('RunProgress', () {
    test('is the paragraphs written of all the run\'s', () {
      final progress = RunProgress({3: 10, 4: 30, 5: 10});
      expect(progress.percent(0), 0);

      progress.running = 3;
      expect(progress.expected, 10);
      expect(progress.percent(0.5), closeTo(10, 1e-9));

      progress
        ..done.add(3)
        ..running = 4;
      expect(progress.percent(0), closeTo(20, 1e-9));
      expect(progress.percent(0.5), closeTo(50, 1e-9));

      progress.done.add(4);
      progress.running = 5;
      expect(progress.percent(1), 100);
      progress.done.add(5);
      expect(progress.percent(0), 100);
    });

    test('never goes back', () {
      final progress = RunProgress({0: 10, 1: 10})..running = 0;
      expect(progress.percent(0.8), closeTo(40, 1e-9));
      expect(progress.percent(0.1), closeTo(40, 1e-9));
      progress.done.add(0);
      progress.running = 1;
      expect(progress.percent(0), 50);
    });

    test('titles count only in a run of nothing else', () {
      final progress = RunProgress({0: 0, 1: 10, 2: 30})..running = 0;
      progress.done.addAll([0, 1]);
      expect(progress.percent(0), 25);

      final titles = RunProgress({0: 0, 1: 0})..running = 0;
      expect(titles.percent(0), 0);
      titles.done.add(0);
      expect(titles.percent(0), 50);
    });
  });
}
