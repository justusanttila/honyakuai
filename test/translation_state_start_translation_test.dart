import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:honyakuai/core/providers/translation_providers.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';

/// Generates a deterministic hash from a string path
String _generateBookId(String path) {
  var hash = 5381;
  for (var i = 0; i < path.length; i++) {
    hash = ((hash << 5) + hash) + path.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

void main() {
  group('TranslationStateNotifier startTranslation flow (select batches + start)', () {
    test('select batches then start translation persists summaries & chapters without UNIQUE errors', () async {
      final epubPath = '新妹魔王の契約者 III.epub';
      expect(File(epubPath).existsSync(), isTrue, reason: 'Test EPUB must exist at project root');

      // In-memory DB for isolation
      final inMemoryDb = AppDatabase.connect(DatabaseConnection.fromExecutor(NativeDatabase.memory()));

      final fakeAiService = AIService(apiKey: '', provider: AIProvider.fakeai, model: 'fakeai-fast');

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(inMemoryDb),
        aiServiceProvider.overrideWithValue(fakeAiService),
      ]);


      addTearDown(() async {
        container.dispose();
        await inMemoryDb.close();
      });

      // Get orchestrator and build batches to simulate user selecting them
      final orchestrator = container.read(translationOrchestratorProvider);
      final epubBook = await orchestrator.loadEpubBook(epubPath);
      final pipeline = EpubPipelineRefactored(book: epubBook);
      final batches = await pipeline.buildTranslationBatches();

      expect(batches, isNotEmpty);

      // Simulate selecting first 2 batches (as the user would in UI)
      final selectedBatchIds = batches.take(2).map((b) => b.id).toList();
      // Convert batch IDs to chapter indices for the new API
      final selectedChapterIndices = <int>[];
      for (final batchId in selectedBatchIds) {
        final batch = batches.firstWhere((b) => b.id == batchId);
        selectedChapterIndices.addAll(batch.getChapterIndices());
      }

      // Now start translation via the TranslationStateNotifier (simulates pressing Start)
      final notifier = container.read(translationStateProvider.notifier);

      // Call startTranslation (this performs full workflow including saving summaries)
      await notifier.startTranslation(
        epubPath: epubPath,
        yamlPath: null,
        selectedChapterIndices: selectedChapterIndices,
      );

      // After completion, ensure database has summaries and translated chapters
      final repo = container.read(translationRepositoryProvider);
      final bookId = _generateBookId(epubPath);

      final summaries = await repo.getChapterSummaries(bookId);
      final translated = await repo.getTranslatedChaptersForBook(bookId);

      expect(summaries.length, greaterThan(0));
      expect(translated.length, greaterThan(0));
    }, timeout: Timeout(Duration(minutes: 3)));
  });
}
