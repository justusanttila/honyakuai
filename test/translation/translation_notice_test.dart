import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/translation_notice.dart';

TranslationRunStats _stats({bool failed = false, String? haltReason}) =>
    TranslationRunStats(
      duration: Duration.zero,
      sentTokens: 0,
      receivedTokens: 0,
      completedBatches: 2,
      totalBatches: 3,
      wasStopped: haltReason != null,
      haltReason: haltReason,
      failures: [
        if (failed)
          BatchFailure(
            batch: TranslationBatch.bookDetails(number: 0),
            message: 'The model gave up.',
          ),
      ],
    );

void main() {
  const completed = TranslationState.completed(
    totalBatches: 3,
    totalTime: Duration.zero,
  );
  const error = TranslationState.error(message: 'No API key.');

  String? title(
    TranslationState state,
    TranslationRunStats? stats, {
    bool automatic = false,
    bool othersWait = false,
  }) => translationNotice(
    state,
    stats,
    automatic: automatic,
    othersWait: othersWait,
  )?.title;

  test('a run the user started says how it ended', () {
    expect(title(completed, _stats()), 'Translation finished');
    expect(
      title(completed, _stats(failed: true)),
      'Translation finished with errors',
    );
    expect(
      title(completed, _stats(haltReason: 'Offline.')),
      'Translation paused',
    );
    expect(title(error, null), 'Translation failed');
    expect(title(const TranslationState.idle(), null), isNull);
  });

  test('a chapter HonyakuAI translated by itself ends quietly', () {
    expect(title(completed, _stats(), automatic: true), isNull);
    expect(title(completed, _stats(failed: true), automatic: true), isNull);
    expect(title(error, null, automatic: true), isNull);
    expect(
      title(completed, _stats(haltReason: 'Offline.'), automatic: true),
      isNull,
    );
  });

  test('unless it was paused with books of the user behind it', () {
    expect(
      title(
        completed,
        _stats(haltReason: 'Offline.'),
        automatic: true,
        othersWait: true,
      ),
      'Translation paused',
    );
    expect(
      title(completed, _stats(), automatic: true, othersWait: true),
      isNull,
    );
  });
}
