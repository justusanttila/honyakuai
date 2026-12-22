import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/language/language_profile.dart';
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

  /// Measures the batches of book [bookId] with [measure]: those numbered
  /// in [only], or all of them. Counting tokens takes seconds for a long
  /// novel, and a minute or more on a phone, so another isolate does it,
  /// and a batch whose text is as it was is not counted twice.
  static Future<BatchEstimates> forBook(
    AppDatabase db,
    String bookId,
    BatchMeasure measure, {
    Set<int>? only,
  }) async {
    final rows = await db
        .customSelect(
          'SELECT batch_index, original_text FROM batches WHERE book_id = ?'
          '${only == null ? '' : ' AND batch_index IN (${only.join(', ')})'}',
          variables: [Variable.withString(bookId)],
        )
        .get();
    if (_countedBook != bookId || _countedLanguages != measure.languages) {
      _counted.clear();
      _countedBook = bookId;
      _countedLanguages = measure.languages;
    }
    final known = <int, int>{};
    final texts = <int, String>{};
    for (final row in rows) {
      final index = row.read<int>('batch_index');
      final text = row.read<String>('original_text');
      if (text.trim().isEmpty) continue;
      final counted = _counted[index];
      if (counted != null && counted.text == _mark(text)) {
        known[index] = counted.tokens;
      } else {
        texts[index] = text;
      }
    }
    if (texts.isEmpty) return known.isEmpty ? empty : BatchEstimates(known);
    final remake = measure.remake;
    final fresh = await Isolate.run(() => _measureElsewhere(texts, remake));
    if (_countedBook == bookId && _countedLanguages == measure.languages) {
      for (final MapEntry(key: index, value: tokens) in fresh.entries) {
        _counted[index] = (text: _mark(texts[index]!), tokens: tokens);
      }
    }
    return BatchEstimates({...known, ...fresh});
  }

  /// The batches counted last, of one book, by number.
  static final _counted = <int, ({(int, int) text, int tokens})>{};
  static String? _countedBook;
  static LanguagePair? _countedLanguages;

  static (int, int) _mark(String text) => (text.length, text.hashCode);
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
