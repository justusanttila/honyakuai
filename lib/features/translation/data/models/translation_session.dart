/// Translation session state for pause/resume support
class TranslationSession {
  final String sessionId;
  final DateTime startTime;
  DateTime? pauseTime;
  DateTime? resumeTime;
  int completedBatches = 0;
  int totalBatches = 0;
  bool isPaused = false;
  bool isCancelled = false;

  Map<String, String> translatedChapters = {}; // chapterId -> html
  Map<String, String> chapterSummaries = {}; // chapterId -> summary
  List<dynamic> glossaryEntries = [];

  Duration get elapsedTime {
    if (pauseTime != null) {
      return pauseTime!.difference(startTime);
    }
    return DateTime.now().difference(startTime);
  }

  double get progressRatio =>
      totalBatches > 0 ? completedBatches / totalBatches : 0.0;

  TranslationSession({
    required this.sessionId,
    required this.totalBatches,
  }) : startTime = DateTime.now();

  void pause() {
    isPaused = true;
    pauseTime = DateTime.now();
  }

  void resume() {
    if (isPaused && pauseTime != null) {
      resumeTime = DateTime.now();
      isPaused = false;
      // Don't reset pauseTime; keep for stats
    }
  }

  void cancel() {
    isCancelled = true;
  }
}

// Helper model for batch job
class TranslationJob {
  final String jobId;
  final String epubPath;
  final String outputDir;
  final List<int>? chapterRange; // [start, end] inclusive, null = all
  TranslationSession? session;
  bool isCompleted = false;
  String? error;

  TranslationJob({
    required this.jobId,
    required this.epubPath,
    required this.outputDir,
    this.chapterRange,
  });
}
