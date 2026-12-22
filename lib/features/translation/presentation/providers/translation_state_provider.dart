import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/language/book_languages.dart';
import '../../../../core/language/languages.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../books/data/book_image_store.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../input/domain/web_novel_source_refill.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/models/translation_batch.dart';
import '../../data/models/translation_session.dart';
import '../../domain/run/batch_retry_policy.dart';
import '../../domain/run/run_batch_loader.dart';
import '../../domain/run/run_batch_selection.dart';
import '../../domain/services/batch_estimates.dart';
import '../../domain/services/batch_resplit.dart';
import '../../domain/services/translation_orchestrator.dart';
import '../../domain/services/streaming_progress.dart';
import '../../domain/services/translation_progress_tracker.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'chapter_status_provider.dart';
import 'translation_state.dart';
import 'web_novel_imports.dart';

part 'translation_state_helpers.dart';
part 'translation_state_notifier.dart';

/// Provider for the current translation session
final translationSessionProvider =
    StateProvider<TranslationSession?>((ref) => null);

/// Provider for is translating flag
final isTranslatingProvider = StateProvider<bool>((ref) => false);

/// The book a translation run is working on, while it runs.
///
/// The rest of the app stays free to open other books and projects during
/// a run; this says which book is busy, so the run can be shown and
/// reached from anywhere, and so its batches that are still to be
/// translated are not edited under it.
class ActiveRun {
  ActiveRun({
    required this.bookId,
    required this.epubPath,
    this.projectId,
    this.title,
    this.pendingBatches,
    this.currentBatch,
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  final String bookId;
  final String epubPath;

  /// The project whose glossary the run reads and adds to.
  final int? projectId;

  /// The book's title, translated when it is.
  final String? title;

  /// Batch indices still to be translated in this run, the running one
  /// included. Null until the run knows them: the whole book is busy then.
  final Set<int>? pendingBatches;

  /// The batch index being translated now; null before the first one
  /// starts. Done with once [pendingBatches] no longer holds it.
  final int? currentBatch;

  /// When the run began. Kept with the run rather than in a widget, so the
  /// elapsed time shown for it survives leaving and reopening a page.
  final DateTime startedAt;

  /// Whether [batchIndex] of [bookId] waits for this run, and so must not
  /// be edited now.
  bool locks(String bookId, int batchIndex) =>
      bookId == this.bookId &&
      (pendingBatches == null || pendingBatches!.contains(batchIndex));

  ActiveRun copyWith({
    int? projectId,
    String? title,
    Set<int>? pendingBatches,
    int? currentBatch,
  }) => ActiveRun(
    bookId: bookId,
    epubPath: epubPath,
    projectId: projectId ?? this.projectId,
    title: title ?? this.title,
    pendingBatches: pendingBatches ?? this.pendingBatches,
    currentBatch: currentBatch ?? this.currentBatch,
    startedAt: startedAt,
  );
}

/// The running translation's book, or null when nothing runs.
final activeRunProvider = StateProvider<ActiveRun?>((ref) => null);

/// The book the latest run was for, so its result shows only with it.
final lastRunBookIdProvider = StateProvider<String?>((ref) => null);

/// Thrown when something would change a book, or a batch of it, that the
/// running translation is still working on.
class BookBusyException implements Exception {
  const BookBusyException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TranslationRunStats {
  final Duration duration;
  final int sentTokens;
  final int receivedTokens;

  /// Of [receivedTokens], those that were the answer itself (text and tool
  /// calls) rather than thinking. Counted here with tiktoken, so it is an
  /// estimate.
  final int writtenTokens;

  /// Received tokens that went to the answer.
  int get writingTokens =>
      writtenTokens < receivedTokens ? writtenTokens : receivedTokens;

  /// Received tokens that went to thinking, shown or hidden: what the
  /// provider counted beyond the answer.
  int get thinkingTokens => receivedTokens - writingTokens;

  final int completedBatches;
  final int totalBatches;
  final bool wasStopped;

  const TranslationRunStats({
    required this.duration,
    required this.sentTokens,
    required this.receivedTokens,
    this.writtenTokens = 0,
    required this.completedBatches,
    required this.totalBatches,
    this.wasStopped = false,
    this.failures = const [],
    this.haltReason,
    this.unfinished = const [],
    this.epubPath,
    this.bookId,
    this.bookTitle,
  });

  /// Why the app stopped the run by itself: the API key was refused, the
  /// account ran out of credit, or the provider stayed out of reach. The
  /// run also counts as stopped then.
  final String? haltReason;

  /// Batches a halted run never got to; continuing translates them along
  /// with the failed ones.
  final List<BatchFailure> unfinished;

  /// The book the run translated.
  final String? bookId;
  final String? bookTitle;

  /// The book the run translated, so its failed batches can be retried.
  final String? epubPath;

  /// Batches that failed in this run, with why.
  final List<BatchFailure> failures;

  bool get hasFailures => failures.isNotEmpty;
}

/// A batch that could not be translated in a run, and why.
class BatchFailure {
  const BatchFailure({
    required this.label,
    required this.message,
    this.batchId,
    this.chapterIndices = const [],
    this.isMetadata = false,
  });

  /// The failed batch, to retry only it.
  final int? batchId;

  final String label;
  final String message;

  /// The chapters the batch held, to translate them again.
  final List<int> chapterIndices;

  /// Whether this was the book metadata (title, author, chapter titles).
  final bool isMetadata;
}

/// What the model request of the running batch is doing right now: waiting
/// for a first answer, thinking, or writing [characters] of its answer.
class GenerationActivity {
  const GenerationActivity({
    required this.phase,
    required this.characters,
    required this.since,
  });

  final GenerationPhase phase;
  final int characters;

  /// When this phase began.
  final DateTime since;
}

/// The running batch's [GenerationActivity]; null between requests.
final generationActivityProvider =
    StateProvider<GenerationActivity?>((ref) => null);

/// Summary from the latest translation run, shown after completion/stop.
final lastTranslationRunStatsProvider =
    StateProvider<TranslationRunStats?>((ref) => null);

/// Per-book set of failed batch indices for the current app session.
/// Used by selection UI to highlight failed batches in red.
final failedBatchIndicesProvider =
    StateProvider.family<Set<int>, String>((ref, bookId) => <int>{});

/// Returns the translated book title (falls back to original title, then 'translated_book').
/// Used by the export dialog to suggest a meaningful default filename.
final translatedBookTitleProvider = FutureProvider<String>((ref) async {
  final repository = ref.read(translationRepositoryProvider);

  final session = ref.watch(translationSessionProvider);
  String? bookId = session?.sessionId;

  if (bookId == null) {
    final epubPath = ref.watch(epubPathProvider);
    if (epubPath == null) return 'translated_book';
    bookId = _generateBookId(epubPath);
  }

  final translated = await repository.getTranslatedMetadata(bookId);
  if (translated != null && (translated['title'] ?? '').isNotEmpty) {
    return translated['title']!;
  }
  final book = await repository.getBook(bookId);
  return book?.title ?? 'translated_book';
});

/// Provider for translation state. Kept alive for the whole app: a run
/// lives in this notifier, and rebuilding it (when the model settings
/// change, or when no screen watches it while the app is in the
/// background) would cut the run off mid-batch.
final translationStateProvider =
    StateNotifierProvider<TranslationStateNotifier, TranslationState>((ref) {
  return TranslationStateNotifier(
    ref: ref,
    progressTracker: TranslationProgressTracker(),
  );
});
