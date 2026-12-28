import 'dart:async';

import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/navigation/top_page.dart';
import '../../core/providers/database_provider.dart';
import '../../services/app_logger.dart';
import '../books/presentation/book_details_jobs.dart';
import '../books/presentation/book_titles_jobs.dart';
import '../translation/presentation/providers/novel_search.dart';
import '../translation/presentation/providers/translation_queue_provider.dart';
import '../translation/presentation/providers/translation_state_provider.dart';
import '../translation/presentation/providers/web_novel_imports.dart';
import 'account_providers.dart';
import 'domain/account_storage.dart';
import 'domain/cloud_config.dart';
import 'domain/library_sync.dart';

/// Opens the library of whoever is signed in, as the app starts: their
/// account's, or the signed-out one. Without a cloud that is always the
/// signed-out one.
Future<AccountStorage> startAccountStorage(
  SharedPreferences preferences,
) async => AccountStorage.start(
  preferences: preferences,
  documents: await getApplicationDocumentsDirectory(),
  signedIn: () async {
    if (!CloudConfig.isConfigured) return null;
    try {
      final account = (await openCloud()).account;
      return account == null ? null : (id: account.id, email: account.email);
    } on Object catch (error, stackTrace) {
      AppLogger().e(
        'Could not read who is signed in',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  },
);

/// Follows the signed-in account: its library opens as it signs in, the
/// signed-out one as it signs out, and an account deleted on another device
/// is noticed. Watched while the app runs (`AccountDatabaseQuestions`).
final accountSwitchingProvider = FutureProvider<void>((ref) async {
  final storage = ref.watch(accountStorageProvider);
  if (storage == null) return;
  final container = ref.container;
  storage
    ..onClosing = (() => stopLibraryWork(container))
    ..onOpened = _showLibrary;
  ref.onDispose(() {
    storage
      ..onClosing = null
      ..onOpened = null;
  });

  final cloud = await ref.watch(cloudProvider.future);
  if (cloud == null) return;
  // The account the open library is for, so a refreshed sign-in of the
  // same account switches nothing.
  var following = storage.slot?.accountId;
  Future<void> follow(String? id, String? email) async {
    if (id == following) return;
    following = id;
    try {
      if (id == null) {
        await storage.signedOut();
        await _checkDeleted(storage, cloud);
      } else {
        await storage.signedIn(id, label: email);
      }
    } on Object catch (error, stackTrace) {
      AppLogger().e(
        'Could not open the account\'s library',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  final changes = cloud.accountChanges.listen(
    (account) => follow(account?.id, account?.email),
  );
  ref.onDispose(changes.cancel);
  // Signed in or out since the app chose its first library.
  await follow(cloud.account?.id, cloud.account?.email);
  unawaited(_checkDeleted(storage, cloud));
});

Future<void> _checkDeleted(
  AccountStorage storage,
  CloudDeletedAccounts cloud,
) async {
  try {
    await storage.checkDeleted(cloud);
  } on Object catch (error) {
    AppLogger().w('Could not check for deleted accounts: $error');
  }
}

/// Stops what writes to the open library before it closes: the sync round
/// and the translation run, which is bound to one of its books. A backup
/// being restored does this too.
Future<void> stopLibraryWork(ProviderContainer container) async {
  await stopRunningWork(container);
  final sync = container.read(librarySyncProvider).value;
  await sync?.stop();
}

/// Stops what is still writing to the library, as Stop would, and waits
/// until it has saved: the translation run keeps the batches it finished,
/// a web novel import the chapters it fetched, Details and titles what was
/// answered, and the library chat what was said before the reply it waits
/// for. Signing out and
/// switching accounts do this before the library closes, so nothing is
/// lost or written into another account's library.
Future<void> stopRunningWork(ProviderContainer container) async {
  final imports = container.read(webNovelImportsProvider.notifier).stopAll();
  final details = container.read(bookDetailsJobsProvider.notifier).stopAll();
  final titles = container.read(bookTitlesProvider.notifier).stopAll();
  if (container.read(isTranslatingProvider)) {
    container.read(translationQueueProvider.notifier).clear();
    container.read(translationStateProvider.notifier).cancelTranslation();
    for (var i = 0; i < 100 && container.read(isTranslatingProvider); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  await imports;
  await details;
  await titles;
  if (container.read(novelSearchProvider.exists)) {
    await container.read(novelSearchProvider).stopAndSave();
  }
}

/// Signs out once running work has stopped and saved, and a last sync
/// round has sent it while still signed in.
Future<void> signOutSaving(ProviderContainer container) async {
  await stopRunningWork(container);
  final sync = container.read(librarySyncProvider).value;
  if (sync == null) return;
  await sync.syncNow();
  await sync.auth.signOut();
}

/// Readies Reset database data while an account is signed in: running work
/// stops and saves, and one round sends it to the account. Whether that
/// round went through, so what is deleted here is all in the account; when
/// it didn't, the user is warned first.
Future<bool> syncBeforeDeleting(ProviderContainer container) async {
  await stopRunningWork(container);
  final sync = container.read(librarySyncProvider).value;
  if (sync == null) return false;
  await sync.syncNow();
  return sync.status == LibrarySyncStatus.synced;
}

/// Reset database data while an account is signed in: the account signs
/// out and its library is deleted from this device, and nowhere else. Its
/// books stay in the account and on its other devices, and signing in here
/// again downloads them as on a new device. Emptying the tables instead
/// would send the deletion to every device.
Future<void> deleteAccountFromDevice(ProviderContainer container) async {
  final storage = container.read(accountStorageProvider);
  final accountId = storage?.slot?.accountId;
  if (storage == null || accountId == null) return;
  await stopRunningWork(container);
  final sync = container.read(librarySyncProvider).value;
  await sync?.auth.signOut();
  await storage.deleteFromDevice(accountId);
}

/// Shows the library that just opened: the book on screen was the other
/// library's.
void _showLibrary() {
  appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
}
