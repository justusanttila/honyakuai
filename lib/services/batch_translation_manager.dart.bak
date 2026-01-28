import '../models/translation_session.dart';

class BatchTranslationManager {
  final List<TranslationJob> _queue = [];
  bool _isProcessing = false;

  /// Add a job to the queue
  void addJob(TranslationJob job) {
    _queue.add(job);
  }

  /// Add multiple jobs
  void addJobs(List<TranslationJob> jobs) {
    _queue.addAll(jobs);
  }

  /// Get queue status
  int get queueLength => _queue.length;
  bool get isProcessing => _isProcessing;
  List<TranslationJob> get pendingJobs => List.unmodifiable(_queue);

  /// Start processing queue
  void startProcessing() {
    if (_isProcessing) return;
    _isProcessing = true;
  }

  /// Pause processing
  void pauseProcessing() {
    _isProcessing = false;
  }

  /// Resume processing
  void resumeProcessing() {
    _isProcessing = true;
  }

  /// Cancel all remaining jobs
  void cancelAll() {
    _queue.clear();
    _isProcessing = false;
  }

  /// Get next pending job
  TranslationJob? getNextJob() => _queue.isNotEmpty ? _queue.first : null;

  /// Mark job as completed and remove from queue
  void completeJob(TranslationJob job) {
    job.isCompleted = true;
    _queue.remove(job);
  }

  /// Mark job as failed
  void failJob(TranslationJob job, String error) {
    job.error = error;
    _queue.remove(job);
  }

  /// Clear completed jobs
  void clearCompleted() {
    _queue.removeWhere((j) => j.isCompleted || j.error != null);
  }
}
