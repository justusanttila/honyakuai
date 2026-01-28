import 'package:freezed_annotation/freezed_annotation.dart';

part 'translation_state.freezed.dart';

@freezed
class TranslationState with _$TranslationState {
  const factory TranslationState.idle() = _Idle;
  
  const factory TranslationState.loading({
    required String message,
  }) = _Loading;
  
  const factory TranslationState.translating({
    required int current,
    required int total,
    required String currentChapter,
    required double progressPercent,
    required Duration elapsedTime,
  }) = _Translating;
  
  const factory TranslationState.paused({
    required int current,
    required int total,
    required String lastChapter,
    required Duration elapsedTime,
  }) = _Paused;
  
  const factory TranslationState.completed({
    required int totalChapters,
    required Duration totalTime,
    required int totalTokens,
    required double totalCost,
  }) = _Completed;
  
  const factory TranslationState.error({
    required String message,
    String? details,
  }) = _Error;
}

@freezed
abstract class TranslationProgress with _$TranslationProgress {
  const factory TranslationProgress({
    required int completedChapters,
    required int totalChapters,
    required String? currentChapter,
    required int totalTokensUsed,
    required double totalCostUsd,
    required DateTime startTime,
    DateTime? pauseTime,
  }) = _TranslationProgress;
  
  const TranslationProgress._();
  
  double get progressPercent => totalChapters > 0 ? (completedChapters / totalChapters) * 100 : 0.0;
  
  Duration get elapsedTime {
    final endTime = pauseTime ?? DateTime.now();
    return endTime.difference(startTime);
  }
}
