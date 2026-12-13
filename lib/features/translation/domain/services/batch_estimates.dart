import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../session/batch_sizing.dart';

/// How many tokens of translation each batch of a book is expected to
/// take, measured the way batches are sized ([BatchMeasure.answerTokens]).
///
/// The estimate above the Translate button adds these up for the selected
/// batches, and a running translation's percentage compares them with what
/// the model has written. Thinking is not part of them: how much a model
/// thinks depends on the model, not on the book.
class BatchEstimates {
  const BatchEstimates(this.answerTokens);

  static const empty = BatchEstimates({});

  /// Expected answer tokens by batch number. A batch whose Japanese is not
  /// on this device yet (a web novel imported on another device) is left
  /// out.
  final Map<int, int> answerTokens;

  /// The answer tokens of batch [batchIndex]; for a batch with no text
  /// here, the average of the others.
  int of(int batchIndex) => answerTokens[batchIndex] ?? _average;

  /// The answer tokens of all [batchIndexes] together.
  int total(Iterable<int> batchIndexes) =>
      batchIndexes.fold(0, (sum, index) => sum + of(index));

  int get _average {
    if (answerTokens.isEmpty) return 0;
    final sum = answerTokens.values.fold(0, (a, b) => a + b);
    return sum ~/ answerTokens.length;
  }

  /// Measures every batch of book [bookId] with [measure]. Counting tokens
  /// takes seconds for a long novel, so another isolate does it.
  static Future<BatchEstimates> forBook(
    AppDatabase db,
    String bookId,
    BatchMeasure measure,
  ) async {
    final rows = await db
        .customSelect(
          'SELECT batch_index, original_text FROM batches WHERE book_id = ?',
          variables: [Variable.withString(bookId)],
        )
        .get();
    final texts = <int, String>{
      for (final row in rows)
        if (row.read<String>('original_text').trim().isNotEmpty)
          row.read<int>('batch_index'): row.read<String>('original_text'),
    };
    if (texts.isEmpty) return empty;
    final remake = measure.remake;
    return BatchEstimates(
      await Isolate.run(() => _measureElsewhere(texts, remake)),
    );
  }
}

Map<int, int> _measureElsewhere(
  Map<int, String> texts,
  BatchMeasure Function() remake,
) {
  final measure = remake();
  return {
    for (final MapEntry(:key, :value) in texts.entries)
      key: measure.answerTokens(value),
  };
}
