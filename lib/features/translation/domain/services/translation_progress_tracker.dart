import '../../data/models/translation_session.dart';
import '../../../../services/app_logger.dart';

/// Service for tracking translation progress and session state
class TranslationProgressTracker {
  TranslationSession? _currentSession;
  final Map<int, String> _batchToChapterName = {};
  int _currentBatchId = 0;
  String _currentChapterName = '';

  /// Initialize with a session
  void setSession(TranslationSession session) {
    _currentSession = session;
  }

  /// Update progress for current batch and chapter
  void updateProgress(int batchId, String chapterName) {
    _currentBatchId = batchId;
    _currentChapterName = chapterName;
    _batchToChapterName[batchId] = chapterName;
  }

  /// Get current chapter name
  String getCurrentChapterName() {
    if (_currentChapterName.isNotEmpty) {
      return _currentChapterName;
    }

    // Fallback to batch-based name
    if (_batchToChapterName.containsKey(_currentBatchId)) {
      return _batchToChapterName[_currentBatchId]!;
    }

    // Final fallback
    return 'Chapter $_currentBatchId';
  }

  /// Get current batch info
  (int batchId, String chapterName) getCurrentBatchInfo() {
    return (_currentBatchId, getCurrentChapterName());
  }

  /// Get session metrics from database
  Future<SessionMetrics> getSessionMetrics(
      dynamic translationRepository) async {
    if (_currentSession == null) {
      return SessionMetrics.empty();
    }

    try {
      // Get all chapters for the book and count fully translated ones
      final chapters = await translationRepository
          .getChaptersByBook(_currentSession!.sessionId);
      int completedChapters = 0;
      for (final chapter in chapters) {
        if (await translationRepository.isChapterFullyTranslated(chapter.id)) {
          completedChapters++;
        }
      }

      return SessionMetrics(
        totalChapters: _currentSession!.totalChapters,
        completedChapters: completedChapters,
        totalTime: _currentSession!.elapsedTime,
      );
    } catch (e) {
      AppLogger().w('Failed to get session metrics from database', error: e);
      // Fallback to session data
      return SessionMetrics(
        totalChapters: _currentSession!.totalChapters,
        completedChapters: 0,
        totalTime: _currentSession!.elapsedTime,
      );
    }
  }

  /// Check if translation is paused
  bool get isPaused => _currentSession?.isPaused ?? false;

  /// Check if translation is cancelled
  bool get isCancelled => _currentSession?.isCancelled ?? false;

  /// Get current progress ratio
  double get progressRatio => _currentSession?.progressRatio ?? 0.0;

  /// Get completed chapters count
  int get completedChapters => _currentSession?.completedChapters ?? 0;

  /// Pause the session
  void pause() {
    _currentSession?.pause();
  }

  /// Resume the session
  void resume() {
    _currentSession?.resume();
  }

  /// Cancel the session
  void cancel() {
    _currentSession?.cancel();
  }

  /// Get current session
  TranslationSession? get currentSession => _currentSession;

  /// Clear current session
  void clearSession() {
    _currentSession = null;
    _batchToChapterName.clear();
    _currentBatchId = 0;
    _currentChapterName = '';
  }
}

/// Metrics for a translation session
class SessionMetrics {
  final int totalChapters;
  final int completedChapters;
  final Duration totalTime;

  SessionMetrics({
    required this.totalChapters,
    required this.completedChapters,
    required this.totalTime,
  });

  factory SessionMetrics.empty() {
    return SessionMetrics(
      totalChapters: 0,
      completedChapters: 0,
      totalTime: Duration.zero,
    );
  }
}
