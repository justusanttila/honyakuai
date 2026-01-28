import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:honyakuai/core/database/daos/chapter_dao.dart';
import 'package:honyakuai/core/database/daos/glossary_dao.dart';
import 'package:honyakuai/core/database/daos/metadata_dao.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/features/translation/domain/usecases/start_translation_usecase.dart';
import 'package:honyakuai/features/translation/domain/usecases/pause_translation_usecase.dart';
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';

/// Provider for TranslationRepository
final translationRepositoryProvider = Provider<TranslationRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return TranslationRepository(db: db);
});

/// Provider for StartTranslationUsecase
final startTranslationUsecaseProvider = Provider<StartTranslationUsecase>((ref) {
  final repository = ref.watch(translationRepositoryProvider);
  final aiService = ref.watch(aiServiceProvider);
  return StartTranslationUsecase(
    repository: repository,
    aiService: aiService,
  );
});

/// Provider for PauseTranslationUsecase
final pauseTranslationUsecaseProvider = Provider<PauseTranslationUsecase>((ref) {
  final repository = ref.watch(translationRepositoryProvider);
  return PauseTranslationUsecase(repository: repository);
});

/// Provider for ExportTranslationUsecase
final exportTranslationUsecaseProvider = Provider<ExportTranslationUsecase>((ref) {
  final repository = ref.watch(translationRepositoryProvider);
  return ExportTranslationUsecase(repository: repository);
});