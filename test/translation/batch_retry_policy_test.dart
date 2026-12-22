import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/run/batch_retry_policy.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';

void main() {
  const policy = BatchRetryPolicy();

  test('an ordinary error is retried after a short wait, up to three '
      'attempts', () {
    final first = policy.after(Exception('x'), attempt: 1, waitsUsed: 0);
    expect(first, isA<RetryBatch>());
    expect((first as RetryBatch).wait, const Duration(milliseconds: 400));
    expect(first.usesAttempt, isTrue);
    final second = policy.after(Exception('x'), attempt: 2, waitsUsed: 0);
    expect((second as RetryBatch).wait, const Duration(milliseconds: 800));
    expect(
      policy.after(Exception('x'), attempt: 3, waitsUsed: 0),
      isA<GiveUpBatch>(),
    );
  });

  test('a batch that came back incomplete is given up at once', () {
    expect(
      policy.after(
        IncompleteTranslationException(
          batch: const TranslationBatch.bookDetails(number: 0),
          missing: const {0: 2},
        ),
        attempt: 1,
        waitsUsed: 0,
      ),
      isA<GiveUpBatch>(),
    );
  });

  test('a refused key stops the run with its message', () {
    final step = policy.after(
      ProviderFatalError('Out of credit.'),
      attempt: 1,
      waitsUsed: 0,
    );
    expect((step as HaltRun).reason, 'Out of credit.');
  });

  test('a temporary error waits longer each time without using an attempt, '
      'then stops the run', () {
    final waits = <Duration>[];
    for (var used = 0; used < 5; used++) {
      final step = policy.after(
        ProviderTemporaryError('Busy.'),
        attempt: 3,
        waitsUsed: used,
      );
      expect((step as RetryBatch).usesAttempt, isFalse);
      waits.add(step.wait);
    }
    expect(waits, BatchRetryPolicy.defaultTemporaryErrorWaits);
    final last = policy.after(
      ProviderTemporaryError('Busy.'),
      attempt: 3,
      waitsUsed: 5,
    );
    expect(
      (last as HaltRun).reason,
      'Stopped after several minutes of retrying: Busy.',
    );
  });
}
