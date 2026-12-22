import '../../../ai/domain/services/ai_service.dart';
import '../services/translation_orchestrator.dart';

/// What a run does after one attempt at a batch failed.
sealed class BatchRetryStep {
  const BatchRetryStep();
}

/// Try the batch again after [wait]. A wait for a temporary error does
/// not use up one of the batch's attempts ([usesAttempt] is false).
class RetryBatch extends BatchRetryStep {
  const RetryBatch(this.wait, {this.usesAttempt = true});

  final Duration wait;
  final bool usesAttempt;
}

/// The batch has failed; the run goes on with the next one.
class GiveUpBatch extends BatchRetryStep {
  const GiveUpBatch();
}

/// No batch would get through now (a refused key, no credit, a provider
/// out of reach for minutes): the run stops, saying [reason].
class HaltRun extends BatchRetryStep {
  const HaltRun(this.reason);

  final String reason;
}

/// Decides, after a failed attempt at a batch, whether to try it again,
/// give it up, or stop the whole run.
class BatchRetryPolicy {
  const BatchRetryPolicy({
    this.maxAttempts = 3,
    this.temporaryErrorWaits = defaultTemporaryErrorWaits,
  });

  /// The first try and two retries.
  final int maxAttempts;

  /// Waits before retrying a batch whose request failed in a way that
  /// passes (see [ProviderTemporaryError]), one after the other.
  final List<Duration> temporaryErrorWaits;

  /// About four minutes in all.
  static const defaultTemporaryErrorWaits = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
  ];

  /// The step after [error] on attempt [attempt] (from 1), when
  /// [waitsUsed] temporary-error waits have gone by for this batch.
  BatchRetryStep after(
    Object error, {
    required int attempt,
    required int waitsUsed,
  }) {
    // What came back is saved; the engine already asked again for the
    // rest, so another round would only cost tokens.
    if (error is IncompleteTranslationException) return const GiveUpBatch();
    // A refused key or no credit: every batch would fail alike.
    if (error is ProviderFatalError) return HaltRun(error.message);
    if (error is ProviderTemporaryError) {
      // Out of reach for minutes: stop the run instead of failing the rest
      // of the book batch after batch.
      if (waitsUsed >= temporaryErrorWaits.length) {
        return HaltRun(
          'Stopped after several minutes of retrying: ${error.message}',
        );
      }
      // A dropped connection or a busy provider: wait it out without
      // using up the batch's attempts.
      return RetryBatch(temporaryErrorWaits[waitsUsed], usesAttempt: false);
    }
    if (attempt >= maxAttempts) return const GiveUpBatch();
    return RetryBatch(Duration(milliseconds: 400 * attempt));
  }
}
