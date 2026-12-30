import 'dart:async';
import 'dart:math' show min;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/database/app_database.dart' show Book;
import '../../../../core/language/languages.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../../../books/domain/book_structure.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../input/domain/web_novel_source_refill.dart';
import '../../../review/domain/review_repository.dart' show ChapterBefore;
import '../../../review/presentation/review_providers.dart'
    show reviewRepositoryProvider;
import '../../data/models/translation_batch.dart';
import '../../data/models/translation_session.dart';
import '../../domain/run/batch_planner.dart';
import '../../domain/run/batch_retry_policy.dart';
import '../../domain/run/run_cost.dart';
import '../../domain/services/translation_orchestrator.dart';
import '../../domain/services/streaming_progress.dart';
import '../../domain/services/translation_progress_tracker.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'translation_state.dart';
import 'web_novel_imports.dart';
import 'chapter_status_provider.dart';

part 'translation_state_helpers.dart';
part 'translation_state_notifier.dart';

/// Provider for the current translation session
final translationSessionProvider = StateProvider<TranslationSession?>(
  (ref) => null,
);

/// Provider for is translating flag
final isTranslatingProvider = StateProvider<bool>((ref) => false);

/// The book a translation run is working on, while it runs.
///
/// The rest of the app stays free to open other books and projects during
/// a run; this says which book is busy, so the run can be shown and
/// reached from anywhere, and so its chapters that are still to be
/// translated are not edited under it.
class ActiveRun {
  ActiveRun({
    required this.bookId,
    required this.epubPath,
    this.projectId,
    this.title,
    this.pendingChapters,
    this.currentChapters = const {},
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  final String bookId;
  final String epubPath;

  /// The project whose glossary the run reads and adds to.
  final int? projectId;

  /// The book's title, translated when it is.
  final String? title;

  /// The indices of the chapters still to be translated in this run, those
  /// of the running batch included ([bookDetailsIndex] for the book
  /// details). Null until the run knows them: the whole book is busy then.
  final Set<int>? pendingChapters;

  /// The chapters being translated now; none before the first batch starts
  /// and between batches.
  final Set<int> currentChapters;

  /// When the run began. Kept with the run rather than in a widget, so the
  /// elapsed time shown for it survives leaving and reopening a page.
  final DateTime startedAt;

  /// Whether the chapter at [chapterIndex] of [bookId] waits for this run,
  /// and so must not be edited now.
  bool locks(String bookId, int chapterIndex) =>
      bookId == this.bookId &&
      (pendingChapters == null || pendingChapters!.contains(chapterIndex));

  ActiveRun copyWith({
    int? projectId,
    String? title,
    Set<int>? pendingChapters,
    Set<int>? currentChapters,
  }) => ActiveRun(
    bookId: bookId,
    epubPath: epubPath,
    projectId: projectId ?? this.projectId,
    title: title ?? this.title,
    pendingChapters: pendingChapters ?? this.pendingChapters,
    currentChapters: currentChapters ?? const {},
    startedAt: startedAt,
  );
}

/// The running translation's book, or null when nothing runs.
final activeRunProvider = StateProvider<ActiveRun?>((ref) => null);

/// The book the latest run was for, so its result shows only with it.
final lastRunBookIdProvider = StateProvider<String?>((ref) => null);

/// Whether HonyakuAI began the latest run by itself, to have the reader's next
/// chapter ready. Nobody waits for such a run, so only its failure is announced.
final lastRunAutomaticProvider = StateProvider<bool>((ref) => false);

/// Thrown when something would change a book, or a chapter of it, that the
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

  /// What the provider charged for the run, when it says.
  final RunCost? cost;

  final int completedBatches;
  final int totalBatches;
  final bool wasStopped;

  const TranslationRunStats({
    required this.duration,
    required this.sentTokens,
    required this.receivedTokens,
    this.writtenTokens = 0,
    this.cost,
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
  const BatchFailure({required this.batch, required this.message});

  /// What is still to be translated of it.
  final TranslationBatch batch;
  final String message;

  String get label => batch.label;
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
final generationActivityProvider = StateProvider<GenerationActivity?>(
  (ref) => null,
);

/// Summary from the latest translation run, shown after completion/stop.
final lastTranslationRunStatsProvider = StateProvider<TranslationRunStats?>(
  (ref) => null,
);

/// The chapters of a book that failed in its latest run, by index
/// ([bookDetailsIndex] for the book details), to show them in red.
final failedChaptersProvider = StateProvider.family<Set<int>, String>(
  (ref, bookId) => <int>{},
);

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
