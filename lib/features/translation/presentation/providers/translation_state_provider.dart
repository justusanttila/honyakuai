import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/translation_session.dart';
import 'translation_state.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';

/// Provider for the current translation session
final translationSessionProvider = StateProvider<TranslationSession?>((ref) => null);

/// Provider for translation state
final translationStateProvider = StateNotifierProvider<TranslationStateNotifier, TranslationState>((ref) {
  return TranslationStateNotifier(
    ref: ref,
  );
});

class TranslationStateNotifier extends StateNotifier<TranslationState> {
  final Ref ref;
  TranslationSession? _currentSession;

  TranslationStateNotifier({required this.ref}) : super(const TranslationState.idle());

  /// Start a new translation
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapters,
  }) async {
    try {
      state = const TranslationState.loading(message: 'Initializing translation...');
      
      // Create new session
      _currentSession = TranslationSession(
        sessionId: DateTime.now().millisecondsSinceEpoch.toString(),
        totalChapters: selectedChapters.length,
      );
      
      ref.read(translationSessionProvider.notifier).state = _currentSession;
      
      // TODO: Implement actual translation logic
      // This will be connected to the translation repository/use case
      
      state = TranslationState.translating(
        current: 0,
        total: selectedChapters.length,
        currentChapter: 'Chapter 1',
        progressPercent: 0.0,
        elapsedTime: Duration.zero,
      );
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to start translation',
        details: e.toString(),
      );
    }
  }

  /// Pause the current translation
  void pauseTranslation() {
    if (_currentSession != null && !_currentSession!.isPaused) {
      _currentSession!.pause();
      
      state = TranslationState.paused(
        current: _currentSession!.completedChapters,
        total: _currentSession!.totalChapters,
        lastChapter: 'Chapter ${_currentSession!.completedChapters}',
        elapsedTime: _currentSession!.elapsedTime,
      );
    }
  }

  /// Resume the paused translation
  void resumeTranslation() {
    if (_currentSession != null && _currentSession!.isPaused) {
      _currentSession!.resume();
      
      state = TranslationState.translating(
        current: _currentSession!.completedChapters,
        total: _currentSession!.totalChapters,
        currentChapter: 'Chapter ${_currentSession!.completedChapters + 1}',
        progressPercent: (_currentSession!.completedChapters / _currentSession!.totalChapters) * 100,
        elapsedTime: _currentSession!.elapsedTime,
      );
    }
  }

  /// Cancel the current translation
  void cancelTranslation() {
    if (_currentSession != null) {
      _currentSession!.cancel();
      _currentSession = null;
      ref.read(translationSessionProvider.notifier).state = null;
      state = const TranslationState.idle();
    }
  }

  /// Update progress during translation
  void updateProgress({
    required int completedChapters,
    required String currentChapter,
  }) {
    if (_currentSession != null) {
      _currentSession!.completedChapters = completedChapters;
      
      final progressPercent = (completedChapters / _currentSession!.totalChapters) * 100;
      
      state = TranslationState.translating(
        current: completedChapters,
        total: _currentSession!.totalChapters,
        currentChapter: currentChapter,
        progressPercent: progressPercent,
        elapsedTime: _currentSession!.elapsedTime,
      );
    }
  }

  /// Mark translation as completed
  void completeTranslation({
    required int totalTokens,
    required double totalCost,
  }) {
    if (_currentSession != null) {
      state = TranslationState.completed(
        totalChapters: _currentSession!.totalChapters,
        totalTime: _currentSession!.elapsedTime,
        totalTokens: totalTokens,
        totalCost: totalCost,
      );
      
      _currentSession = null;
      ref.read(translationSessionProvider.notifier).state = null;
    }
  }

  /// Handle translation error
  void setError(String message, {String? details}) {
    state = TranslationState.error(message: message, details: details);
  }
}

/// Provider for translation progress tracking
final translationProgressProvider = StateProvider<TranslationProgress?>((ref) => null);
