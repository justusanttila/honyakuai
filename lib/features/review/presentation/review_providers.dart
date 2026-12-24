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
import '../../reader/domain/reader_document.dart' show chapterIdOfKey;
import '../../reader/presentation/reader_providers.dart'
    show readerPositionProvider;
import '../../translation/domain/session/translation_context_settings.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../domain/added_paragraphs.dart';
import '../domain/chat_title.dart';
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
    isChapterBusy: (bookId, chapterIndex) =>
        ref.read(activeRunProvider)?.locks(bookId, chapterIndex) ?? false,
    targetLanguage: () => ref.read(targetLanguageProvider),
  ),
);

/// The book's chapters as the review list shows them, without their text.
final reviewChaptersProvider = StreamProvider.autoDispose
    .family<List<ReviewChapter>, String>(
      (ref, bookId) =>
          ref.watch(reviewRepositoryProvider).watchChapters(bookId),
    );

/// One chapter with its text; null when the book has no such chapter.
final openChapterProvider = StreamProvider.autoDispose
    .family<OpenChapter?, ({String bookId, int chapterIndex})>(
      (ref, at) => ref
          .watch(reviewRepositoryProvider)
          .watchChapter(at.bookId, at.chapterIndex),
    );

/// The chapter open in the review screen, by its index, per book.
final selectedReviewChapterProvider = StateProvider.family<int?, String>(
  (ref, bookId) => null,
);

/// Where the user is in the Review tab, per book, for the assistant. Kept
/// after the Review tab closes, so the assistant still knows what was
/// open last.
final reviewPositionProvider = StateProvider.family<ReviewPosition?, String>(
  (ref, bookId) => null,
);

/// The paragraph (`c12.3`) marked in the open chapter, per book, where the
/// arrows through the notes go on from. Null when none is.
final reviewMarkedProvider = StateProvider.family<String?, String>(
  (ref, bookId) => null,
);

/// Paragraphs added to the assistant's next message, per book, oldest
/// first. Kept while the reader or the Review tab closes; cleared when the
/// message is sent.
final addedParagraphsProvider =
    StateProvider.family<List<AddedParagraph>, String>(
      (ref, bookId) => const [],
    );

/// Only chapters with something to look at.
final reviewNeedsAttentionOnlyProvider = StateProvider<bool>((ref) => false);

/// The latest edits of the book's translation, newest last, for undo.
final translationEditsProvider = StreamProvider.autoDispose
    .family<List<TranslationEdit>, String>(
      (ref, bookId) => ref.watch(reviewRepositoryProvider).watchEdits(bookId),
    );

/// The open project's glossary, which is the one the open book is checked
/// and edited against.
Future<List<GlossaryEntry>> loadGlossary(
  AppDatabase database,
  int? projectId,
) => GlossaryRepository(database: database).fetchGlossary(projectId: projectId);

/// What the assistant reads and changes a book with: the Assistant tab's,
/// and Ask's follow-ups. Null without a model that can call tools.
final editorWorkspaceProvider = Provider.family<EditorWorkspace?, String>((
  ref,
  bookId,
) {
  final ai = ref.watch(aiServiceProvider);
  if (ai == null || ai.toolBackend == null || !ai.supportsToolCalls) {
    return null;
  }
  final repository = ref.watch(reviewRepositoryProvider);
  return EditorWorkspace(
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
    retranslate: (chapterIndex, cancelToken, turnId, {onlyMissing = false}) async {
      final chapter = await repository.retranslate(
        bookId: bookId,
        chapterIndex: chapterIndex,
        onlyMissing: onlyMissing,
        turnId: turnId,
        aiService: ai,
        glossary: await loadGlossary(
          ref.read(databaseProvider),
          ref.read(currentProjectIdProvider),
        ),
        settings: ref.read(translationContextSettingsProvider),
        cancelToken: cancelToken,
      );
      final open = chapter.paragraphCount - chapter.translatedCount;
      return 'Chapter ${chapter.number} translated: '
          '${open == 0 ? 'complete' : '$open paragraphs have no translation'}, '
          '${chapter.issues.length} issue(s).';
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
    readersPlace: () async {
      final key = ref.read(readerPositionProvider(bookId))?.chapterKey;
      final id = key == null ? null : chapterIdOfKey(key);
      final chapter = id == null
          ? null
          : await ref.read(databaseProvider).chaptersDao.getChapter(id);
      return chapter == null || chapter.bookId != bookId
          ? null
          : (chapterIndex: chapter.chapterIndex, number: null);
    },
    onEdit: (_) {},
    onTitlesChanged: () =>
        ref.read(bookStructureRevisionProvider.notifier).state++,
  );
});

/// The editing assistant for a book; null without a model.
final editorChatProvider = ChangeNotifierProvider.autoDispose
    .family<EditorChat?, String>((ref, bookId) {
      final ai = ref.watch(aiServiceProvider);
      final backend = ai?.toolBackend;
      final workspace = ref.watch(editorWorkspaceProvider(bookId));
      if (ai == null || backend == null || workspace == null) return null;
      final chat = EditorChat(
        workspace: workspace,
        backend: backend,
        model: ai.model,
        database: ref.watch(databaseProvider),
        contextLength: () =>
            ref.read(translationContextSettingsProvider).contextLength,
        position: () => ref.read(reviewPositionProvider(bookId)),
        writeTitle: (entries) => writeChatTitle(ai, entries),
      );
      chat.load();
      return chat;
    });

/// One of a book's stored chats with the assistant, as the list of recent
/// ones shows it: by the title the model gave it, or else its first
/// question. It [waits] when changes in it are still to be approved.
typedef RecentChat = ({int id, String title, DateTime updatedAt, bool waits});

/// The book's recent chats with the assistant, the one used last first.
final recentChatsProvider = StreamProvider.autoDispose
    .family<List<RecentChat>, String>(
      (ref, bookId) => ref
          .watch(databaseProvider)
          .aiSessionsDao
          .watchSessions(bookId, EditorChat.kind, limit: EditorChat.keptChats)
          .map(
            (rows) => [
              for (final row in rows)
                (
                  id: row.id,
                  title:
                      row.title ??
                      row.question ??
                      EditorChat.questionInMessages(row.messages ?? '[]') ??
                      'Untitled chat',
                  updatedAt: row.updatedAt,
                  waits: row.waits,
                ),
            ],
          ),
    );

/// The paragraphs (`c12.3`) the review screen should mark, scrolling to the
/// first, set when the reader opens a passage in Review & edit. Empty once
/// the screen has done so.
final reviewFocusProvider = StateProvider.family<List<String>, String>(
  (ref, bookId) => const [],
);

/// Asks the main screen to switch to a tab (0 Translate, 1 Review & edit,
/// 2 Read). The screen clears it once done.
final mainTabRequestProvider = StateProvider<int?>((ref) => null);
