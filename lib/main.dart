import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/platform/window_state.dart';
import 'features/translation/presentation/widgets/book_file_drop.dart';
import 'core/presentation/app_scroll_behavior.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/ai_service_provider.dart';
import 'core/database/app_database.dart';
import 'core/database/book_id_upgrade.dart';
import 'core/utils/app_licenses.dart';
import 'core/utils/old_app_data.dart';
import 'features/projects/presentation/project_controller.dart';
import 'features/translation/presentation/providers/translation_state.dart';
import 'features/translation/presentation/providers/translation_queue_provider.dart';
import 'features/translation/presentation/providers/translation_state_provider.dart';
import 'features/books/presentation/book_files_cleanup.dart';
import 'features/books/presentation/library_screen.dart';
import 'core/navigation/top_page.dart';
import 'core/presentation/app_theme.dart';
import 'features/translation/presentation/widgets/run_status_bar.dart';
import 'features/translation/presentation/widgets/translation_queue_panel.dart';
import 'features/ai/domain/services/ai_service.dart';
import 'services/app_logger.dart';
import 'services/background_work.dart';
import 'services/chapter_notices.dart';
import 'services/work_notices.dart';
import 'features/books/presentation/book_navigation.dart';
import 'features/follow/presentation/follow_provider.dart';
import 'features/account/account_providers.dart';
import 'features/account/account_switching.dart';
import 'features/account/presentation/account_database_questions.dart';
import 'core/providers/database_provider.dart';
import 'features/review/presentation/upgrade_recheck.dart';
import 'features/settings/presentation/app_update.dart';
import 'features/settings/presentation/eula_dialog.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The Licenses page lists these beside the packages'.
  registerAppLicenses(honyakuAiLicenses);

  // Desktop data from before the dev.anttila id moves over on first start,
  // before anything opens files in the new folder.
  await moveOldDesktopData();

  // Keep a log on disk for failures nobody was watching.
  await LogFile.instance.open();

  // Initialize SharedPreferences
  final prefs = await SharedPreferences.getInstance();

  // Books stored under a hash of their file's path move to ids that name
  // the book, before anything reads them by id.
  await upgradeBookIds(AppDatabase(), prefs);

  // The signed-in account's library, or the books added signed out.
  final storage = await startAccountStorage(prefs);
  // A library adopted from before upgrades its book ids too.
  await upgradeBookIds(AppDatabase(), prefs);

  // On phones: keep translating and importing with the app in the
  // background, and say when a run finished there.
  BackgroundWork.instance.init(prefs);
  await WorkNotices.instance.init();

  // Desktop: the window opens where and as large as it was left.
  await WindowState.restore();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        accountStorageProvider.overrideWithValue(storage),
      ],
      child: const TranslatorApp(),
    ),
  );
  unawaited(WindowState.applyExpandedState());
}

class TranslatorApp extends ConsumerStatefulWidget {
  const TranslatorApp({super.key});

  @override
  ConsumerState<TranslatorApp> createState() => _TranslatorAppState();
}

class _TranslatorAppState extends ConsumerState<TranslatorApp> {
  /// Names the translation run to [BackgroundWork].
  static const _translationKey = 'translation';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_launch()));
  }

  /// The license agreement comes first, once, before anything else asks.
  /// Then a newer version is offered once a launch, a little after start so
  /// it doesn't hold up the library. Debug builds aren't released.
  Future<void> _launch() async {
    final context = appNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    await EulaGate.atLaunch(context, ref.read(sharedPreferencesProvider));
    // A tap on "3 new chapters" opens that book.
    unawaited(ChapterNotices.instance.init(_openBook));
    if (kDebugMode) return;
    await Future<void>.delayed(const Duration(seconds: 3));
    final later = appNavigatorKey.currentContext;
    if (later != null && later.mounted) await offerUpdate(later);
  }

  void _openBook(String bookId) {
    final context = appNavigatorKey.currentContext;
    if (context != null && context.mounted) {
      unawaited(BookRoutes.openPage(context, bookId));
    }
  }

  /// Keeps a translation run alive in the background, with its progress in
  /// the notification, and says how it ended if nobody is looking.
  void _watchTranslation() {
    final work = BackgroundWork.instance;
    ref.listen(isTranslatingProvider, (_, translating) {
      if (translating) {
        if (!work.isHeld(_translationKey)) {
          work.hold(_translationKey, 'Translating');
        }
      } else {
        work.release(_translationKey);
      }
    });
    ref.listen(translationStateProvider, (_, state) {
      state.maybeWhen(
        translating: (current, total, chapter, percent, _) {
          if (work.isHeld(_translationKey)) {
            work.hold(
              _translationKey,
              'Translating ${current + 1} of $total '
              '(${percent.floor()}%): $chapter',
            );
          }
        },
        completed: (totalBatches, _) {
          final stats = ref.read(lastTranslationRunStatsProvider);
          final failed = stats?.failures.length ?? 0;
          WorkNotices.instance.show(
            id: WorkNotices.translation,
            title: stats?.haltReason != null
                ? 'Translation paused'
                : stats?.wasStopped == true
                ? 'Translation stopped'
                : failed > 0
                ? 'Translation finished with errors'
                : 'Translation finished',
            message: stats == null
                ? '$totalBatches batches translated.'
                : '${stats.bookTitle == null ? '' : '${stats.bookTitle}: '}'
                      '${stats.completedBatches} of ${stats.totalBatches} '
                      'batches translated'
                      '${failed > 0 ? ', $failed failed: '
                                '${stats.failures.first.message}' : '.'}',
          );
        },
        error: (message, _) {
          WorkNotices.instance.show(
            id: WorkNotices.translation,
            title: 'Translation failed',
            message: message,
          );
        },
        orElse: () {},
      );
    });
  }

  /// Puts what the model is doing in the notification's second line.
  void _watchActivity() {
    ref.listen(generationActivityProvider, (_, activity) {
      BackgroundWork.instance.describe(
        _translationKey,
        switch (activity?.phase) {
          null => null,
          GenerationPhase.waiting => 'Waiting for the model…',
          GenerationPhase.thinking => 'The model is thinking…',
          GenerationPhase.writing =>
            activity!.characters < 1000
                ? 'Writing the translation…'
                : 'Writing the translation… '
                      '${activity.characters ~/ 1000}k characters',
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    _watchTranslation();
    _watchActivity();
    // Created now, so the queue goes on after runs started by hand too.
    ref.watch(translationQueueProvider.select((_) => null));
    // Sync runs while the app does, not only once Settings opened.
    ref.watch(librarySyncProvider.select((_) => null));
    ref.watch(upgradeRecheckProvider.select((_) => null));
    // Followed novels are checked for new chapters while the app is open.
    ref.watch(followProvider.select((_) => null));

    // Initialize settings
    ref.watch(apiKeyInitializerProvider);
    ref.watch(aiProviderInitializerProvider);
    ref.watch(selectedModelInitializerProvider);
    ref.watch(sourceLanguageInitializerProvider);
    ref.watch(targetLanguageInitializerProvider);
    ref.watch(honorificsDefaultProvider.select((_) => null));
    ref.watch(filePathInitializerProvider);
    ref.watch(projectInitializerProvider);
    ref.watch(bookFilesCleanupProvider);
    ref.watch(aiTemperatureInitializerProvider);

    // Auto-fetch and validate models on startup
    ref.watch(modelsAutoFetchProvider);

    // Initialize settings auto-save
    ref.watch(settingsAutoSaveProvider);

    return MaterialApp(
      title: 'HonyakuAI',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      home: const LibraryScreen(),
      navigatorKey: appNavigatorKey,
      navigatorObservers: [appTopPage],
      // The running translation shows in a bar under every page.
      // F11 makes the window full screen on desktop, and a book file
      // dropped on the window opens the Import screen. Packages still on
      // the SDK's Material library (window_manager, super_sliver_list) get
      // the app's theme through material_ui's bridge.
      // ignore: deprecated_member_use
      builder: (context, child) => MaterialUiCompatibilityBridge(
        child: FullScreenShortcut(
          child: BookFileDropHost(
            child: RunBarHost(
              child: QueueDockHost(
                child: AccountDatabaseQuestions(child: child!),
              ),
            ),
          ),
        ),
      ),
      scrollBehavior: AppScrollBehavior(),
      debugShowCheckedModeBanner: false,
    );
  }
}
