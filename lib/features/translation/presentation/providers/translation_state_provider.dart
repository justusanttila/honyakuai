import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/models/translation_batch.dart';
import '../../data/models/translation_session.dart';
import '../../data/repositories/translation_repository.dart';
import '../../domain/services/translation_orchestrator.dart';
import '../../domain/services/streaming_progress.dart';
import '../../domain/services/translation_progress_tracker.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'chapter_status_provider.dart';
import 'translation_state.dart';

part 'translation_state_helpers.dart';
part 'translation_state_notifier.dart';

/// Provider for the current translation session
final translationSessionProvider =
    StateProvider<TranslationSession?>((ref) => null);

/// Provider for is translating flag
final isTranslatingProvider = StateProvider<bool>((ref) => false);

class TranslationRunStats {
  final Duration duration;
  final int sentTokens;
  final int receivedTokens;
  final int completedBatches;
  final int totalBatches;
  final bool wasStopped;

  const TranslationRunStats({
    required this.duration,
    required this.sentTokens,
    required this.receivedTokens,
    required this.completedBatches,
    required this.totalBatches,
    this.wasStopped = false,
    this.failures = const [],
    this.epubPath,
  });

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
