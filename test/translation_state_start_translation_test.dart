import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:honyakuai/core/providers/translation_providers.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';

/// Generates a deterministic hash from a string path
String _generateBookId(String path) {
  // Normalize path to lowercase for case-insensitive file systems (Windows)
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

/// A real novel the test runs on. It is not in the repository, so the test
/// runs only where a copy sits at the project root.
const _testEpub = '新妹魔王の契約者 III.epub';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(
      'TranslationStateNotifier startTranslation flow (select batches + start)',
      () {
    test(
        'select batches then start translation persists summaries & chapters without UNIQUE errors',
        () async {
      const epubPath = _testEpub;

      // In-memory DB for isolation
      final inMemoryDb =
          AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));

      final fakeAiService = AIService(
          apiKey: '', provider: AIProvider.fakeai, model: 'fakeai-fast');

      // Mock SharedPreferences
      SharedPreferences.setMockInitialValues({});

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(inMemoryDb),
        aiServiceProvider.overrideWithValue(fakeAiService),
        sharedPreferencesProvider
            .overrideWithValue(await SharedPreferences.getInstance()),
      ]);

      addTearDown(() async {
        container.dispose();
        await inMemoryDb.close();
      });

      // Get orchestrator and build batches to simulate user selecting them
      final orchestrator = container.read(translationOrchestratorProvider);
      assert(orchestrator != null, 'Orchestrator should not be null in test');
      final epubBook = await orchestrator!.loadEpubBook(epubPath);
      final pipeline = EpubPipelineRefactored(book: epubBook);
      final batches = await pipeline.buildTranslationBatches();

      expect(batches, isNotEmpty);

      // Simulate selecting first batch (as the user would in UI)
      final selectedBatchIds = batches.take(1).map((b) => b.id).toList();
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
        translateMetadata: false,
      );

      // After completion, ensure database has translated batches
      final repo = container.read(translationRepositoryProvider);
      final bookId = _generateBookId(epubPath);

      final dbBatches = await repo.getBatchesForBook(bookId);
      final translatedBatches = dbBatches.where((b) => b.isTranslated).toList();

      expect(translatedBatches.length, greaterThan(0),
          reason: 'At least one batch should be marked as translated');

      // Optionally verify junctions exist for translated content batches (skip metadata batch)
      for (final batch in translatedBatches) {
        if (batch.batchType == 'metadata') continue; // Metadata batch doesn't have real chapter junctions
        final junctions = await repo.getJunctionsForBatch(batch.id);
        expect(junctions.length, greaterThan(0),
            reason:
                'Translated content batch ${batch.id} should have chapter junctions');
      }
    },
        timeout: Timeout(Duration(minutes: 3)),
        skip: File(_testEpub).existsSync()
            ? false
            : 'needs $_testEpub at the project root');
  });
}
