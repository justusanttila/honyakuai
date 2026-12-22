import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';

// Re-export translation state provider
export 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
final translationRepositoryProvider = Provider<TranslationRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return TranslationRepository(db: db);
});

/// Provider for TranslationOrchestrator
final translationOrchestratorProvider =
    Provider.autoDispose<TranslationOrchestrator?>((ref) {
  final aiService = ref.watch(aiServiceProvider);
  if (aiService == null) return null;
  
  return TranslationOrchestrator(
    aiService: aiService,
    translationRepository: ref.watch(translationRepositoryProvider),
  );
});

/// Provider for TranslationProgressTracker
final translationProgressTrackerProvider =
    Provider.autoDispose<TranslationProgressTracker>((ref) {
  return TranslationProgressTracker();
});

/// Provider for ExportTranslationUsecase
final exportTranslationUsecaseProvider =
    Provider<ExportTranslationUsecase>((ref) {
  final repository = ref.watch(translationRepositoryProvider);
  return ExportTranslationUsecase(repository: repository);
});
