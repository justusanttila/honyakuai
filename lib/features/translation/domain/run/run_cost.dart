import 'package:multi_provider_ai/multi_provider_ai.dart' show formatUsd;

import '../../data/models/translation_batch.dart';

/// Adds up what the provider charged for a run's requests, failed attempts
/// included. Only OpenRouter and Venice say what an answer cost.
class RunCost {
  double _total = 0;
  double _chapters = 0;
  final _chapterIndices = <int>{};
  bool _known = false;
  bool _missing = false;

  /// Takes one request's [cost] in dollars, made for [batch]. Null when the
  /// provider didn't say, as for an answer that was stopped halfway.
  void add(double? cost, TranslationBatch batch) {
    if (cost == null) {
      _missing = true;
      return;
    }
    _known = true;
    _total += cost;
    if (batch.isBookDetails) return;
    _chapters += cost;
    _chapterIndices.addAll(batch.chapterIndices);
  }

  /// "$0.034 ($0.011 a chapter)", for the finished run's card. Null when the
  /// provider never said what an answer cost.
  String? get text {
    if (!_known) return null;
    final total = '${_missing ? 'at least ' : ''}${formatUsd(_total)}';
    final chapters = _chapterIndices.length;
    return chapters < 2
        ? total
        : '$total (${formatUsd(_chapters / chapters)} a chapter)';
  }
}
