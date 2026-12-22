import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import '../../glossary/data/repositories/glossary_repository.dart';
import '../../glossary/presentation/providers/glossary_provider.dart';
import '../../translation/domain/session/translation_context_settings.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../domain/added_paragraphs.dart';
import '../domain/editor_chat.dart';
import '../domain/editor_tools.dart';
import '../domain/passage_retranslator.dart';
import '../domain/review_position.dart';
import '../domain/review_repository.dart';

export '../../../core/providers/project_provider.dart'
    show currentBookIdProvider;

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => ReviewRepository(
    database: ref.watch(databaseProvider),
    isBatchBusy: (bookId, batchIndex) =>
        ref.read(activeRunProvider)?.locks(bookId, batchIndex) ?? false,
    targetLanguage: () => ref.read(targetLanguageProvider),
  ),
);

final reviewBatchesProvider =
    StreamProvider.autoDispose.family<List<ReviewBatch>, String>(
      (ref, bookId) => ref.watch(reviewRepositoryProvider).watchBatches(bookId),
    );

/// The batch open in the review screen, per book.
final selectedReviewBatchProvider =
    StateProvider.family<int?, String>((ref, bookId) => null);

/// Where the user is in the Review tab, per book, for the assistant. Kept
/// after the Review tab closes, so the assistant still knows what was
/// open last.
final reviewPositionProvider =
    StateProvider.family<ReviewPosition?, String>((ref, bookId) => null);

/// Paragraphs added to the assistant's next message, per book, oldest
/// first. Kept while the reader or the Review tab closes; cleared when the
/// message is sent.
final addedParagraphsProvider =
    StateProvider.family<List<AddedParagraph>, String>(
      (ref, bookId) => const [],
    );

/// Only batches with something to look at.
final reviewNeedsAttentionOnlyProvider = StateProvider<bool>((ref) => false);

/// Edits made by hand in the review screen, newest last, for undo.
final manualEditsProvider =
    StateProvider.family<List<TranslationEdit>, String>((ref, bookId) => []);


/// The open project's glossary, which is the one the open book is checked
/// and edited against.
Future<List<GlossaryEntry>> loadGlossary(
  AppDatabase database,
  int? projectId,
) => GlossaryRepository(database: database).fetchGlossary(projectId: projectId);

/// The editing assistant for a book; null without a model.
final editorChatProvider =
    ChangeNotifierProvider.autoDispose.family<EditorChat?, String>((
  ref,
  bookId,
) {
  final ai = ref.watch(aiServiceProvider);
  final backend = ai?.toolBackend;
  if (ai == null || backend == null || !ai.supportsToolCalls) return null;
  final repository = ref.watch(reviewRepositoryProvider);
  final workspace = EditorWorkspace(
    bookId: bookId,
    repository: repository,
    loadGlossary: () => loadGlossary(
      ref.read(databaseProvider),
      ref.read(currentProjectIdProvider),
    ),
    saveGlossary: (entry) async {
      final manager = ref.read(glossaryManagerProvider.notifier);
      if (entry.id != null) {
        await manager.updateEntry(entry.id!, entry);
      } else {
        await manager.addEntry(entry);
      }
    },
    retranslate: (batchIndex, cancelToken) async {
      final batch = await repository.retranslate(
        bookId: bookId,
        batchIndex: batchIndex,
        aiService: ai,
        glossary: await loadGlossary(
      ref.read(databaseProvider),
      ref.read(currentProjectIdProvider),
    ),
        settings: ref.read(translationContextSettingsProvider),
        cancelToken: cancelToken,
      );
      return 'Batch $batchIndex translated again: ${batch.status}, '
          '${batch.issues.length} issue(s).';
    },
    retranslatePassages: (targets, cancelToken, turnId) =>
        PassageRetranslator(
          repository: repository,
          bookId: bookId,
          model: passageModelFor(ai),
        ).run(
          targets,
          glossary: () => loadGlossary(
            ref.read(databaseProvider),
            ref.read(currentProjectIdProvider),
          ),
          cancelToken: cancelToken,
          turnId: turnId,
        ),
    onEdit: (_) {},
    onTitlesChanged: () =>
        ref.read(bookStructureRevisionProvider.notifier).state++,
  );
  final chat = EditorChat(
    workspace: workspace,
    backend: backend,
    model: ai.model,
    database: ref.watch(databaseProvider),
    contextLength: () =>
        ref.read(translationContextSettingsProvider).contextLength,
    position: () => ref.read(reviewPositionProvider(bookId)),
  );
  chat.load();
  return chat;
});

/// The paragraphs (`b12.3`) the review screen should mark, scrolling to the
/// first, set when the reader opens a passage in Review & edit. Empty once
/// the screen has done so.
final reviewFocusProvider =
    StateProvider.family<List<String>, String>((ref, bookId) => const []);

/// Asks the main screen to switch to a tab (0 Translate, 1 Review & edit,
/// 2 Read). The screen clears it once done.
final mainTabRequestProvider = StateProvider<int?>((ref) => null);
