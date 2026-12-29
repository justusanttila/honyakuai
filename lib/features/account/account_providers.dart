import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/cloud/supabase_cloud.dart';
import 'package:encrypted_sync/cloud/time_limit_client.dart';
import 'package:encrypted_sync/crypto/encrypted_cloud.dart';
import 'package:encrypted_sync/crypto/key_vault.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/database_provider.dart';
import '../books/data/book_image_store.dart';
import '../settings/presentation/app_update.dart' show honyakuStore;
import '../reader/data/reading_places.dart';
import 'domain/cloud_config.dart';
import 'domain/library_sync.dart';
import 'domain/pulled_changes.dart';

/// Where HonyakuAI keeps the account's keys on this device. One instance
/// for the whole app: on macOS each change rewrites one keychain item.
final KeyVault honyakuKeyVault = appVault(CloudConfig.app);

/// The cloud this build is configured for ([CloudConfig]), or null. The
/// signed-in session is kept between launches.
final cloudProvider = FutureProvider<SupabaseCloud?>((ref) async {
  if (!ref.watch(cloudConfiguredProvider)) return null;
  return openCloud();
});

Future<SupabaseCloud>? _cloud;

/// Connects to the cloud once, for [cloudProvider] and for the app's start,
/// which opens the signed-in account's library. The session kept from the
/// last launch is read from the device, so who is signed in is known
/// without the network.
Future<SupabaseCloud> openCloud() => _cloud ??= () async {
  await Supabase.initialize(
    url: CloudConfig.url,
    publishableKey: CloudConfig.key,
    httpClient: TimeLimitClient(http.Client()),
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.implicit,
    ),
  );
  return SupabaseCloud(Supabase.instance.client, appSchema: CloudConfig.app);
}();

/// Sync while the app runs, or null without a cloud.
final librarySyncProvider = FutureProvider<LibrarySync?>((ref) async {
  final cloud = await ref.watch(cloudProvider.future);
  if (cloud == null) return null;
  final db = ref.watch(databaseProvider);
  final storage = ref.watch(accountStorageProvider);
  // Built again once the library's account is known, which can be after its
  // database opened.
  ref.watch(openLibraryProvider);
  // Which account the open library is (read now: the provider is built
  // again for the next one).
  final bound = storage?.boundAccount;
  final preferences = await SharedPreferences.getInstance();
  final deviceId = await _deviceId(preferences);
  final package = await PackageInfo.fromPlatform();
  final keys = AccountKeys(
    auth: cloud,
    directory: cloud,
    keyringFor: (accountId) => Keyring(
      keys: cloud,
      vault: honyakuKeyVault,
      accountId: accountId,
      deviceId: deviceId,
      app: CloudConfig.app,
    ),
    // Every book is in the account's library, named for the account.
    projectOf: (_) async => cloud.account?.id,
    platform: _platform(),
  );
  final places = ReadingPlaces(db, preferences);
  final sync = LibrarySync(
    db: db,
    auth: cloud,
    sealedDirectory: EncryptedDirectory(cloud, keys),
    store: EncryptedDocumentStore(cloud, keys),
    files: EncryptedFileStore(cloud, keys),
    space: cloud,
    keys: keys,
    pictures: ref.watch(bookImageStoreProvider),
    deviceId: deviceId,
    // Each account has its library; without them (tests) the device is
    // bound to the first account that syncs.
    boundAccount: () async => bound ?? preferences.getString(accountBoundKey),
    bindAccount: (id) async {
      if (storage == null) await preferences.setString(accountBoundKey, id);
    },
    onAccountDeleted: storage?.accountDeletedHere,
    readingAt: places.chapterAt,
    versions: cloud,
    build: int.tryParse(package.buildNumber),
    billing: cloud,
    storeCheckout: honyakuStoreCheckout(cloud, Distribution.current),
  );
  // Places read before sync, so another device can take them up.
  await places.backfill();
  final changes = cloud.accountChanges.listen((_) => sync.requestSync());
  final pulled = sync.pulled.listen((scopes) => showPulledChanges(ref, scopes));
  final lifecycle = AppLifecycleListener(onResume: sync.resumed);
  ref.onDispose(() {
    lifecycle.dispose();
    changes.cancel();
    pulled.cancel();
    sync.dispose();
    keys.dispose();
  });
  sync.start();
  return sync;
});

/// The app store that sells the plan in a build from [distribution]:
/// Google Play, or the App Store on iPhone, iPad and Mac. Null elsewhere:
/// the plan is bought on anttila.dev.
PlanStore? planStoreOf(Distribution distribution) => switch (distribution) {
  Distribution.googlePlay => PlanStore.googlePlay,
  Distribution.appStore || Distribution.macAppStore => PlanStore.appStore,
  _ => null,
};

/// Buying Anttila Sync in the store this build came from, or null.
StoreCheckout? honyakuStoreCheckout(
  SupabaseCloud cloud,
  Distribution distribution,
) {
  final store = planStoreOf(distribution);
  final appId = honyakuStore.appId;
  if (store == null || appId == null) return null;
  return StoreCheckout(
    billing: cloud,
    store: store,
    appId: appId,
    products: {SyncPlan.sync: storeProductId(appId, SyncPlan.sync)},
    spaceProducts: storeSpaceProducts(appId),
    accountId: () => cloud.account?.id,
  );
}

/// This installation's id: which device a batch and a key request are.
Future<String> _deviceId(SharedPreferences preferences) async {
  const key = 'accountSync.deviceId';
  final existing = preferences.getString(key);
  if (existing != null) return existing;
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  final id =
      '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  await preferences.setString(key, id);
  return id;
}

/// What kind of device this is, which names it in the account's list of
/// devices. An iPad is told from an iPhone by its screen.
DevicePlatform _platform() {
  if (Platform.isAndroid) return DevicePlatform.android;
  if (Platform.isIOS) {
    final display = PlatformDispatcher.instance.displays.firstOrNull;
    if (display == null) return DevicePlatform.iphone;
    final size = display.size / display.devicePixelRatio;
    return size.shortestSide >= 600
        ? DevicePlatform.ipad
        : DevicePlatform.iphone;
  }
  if (Platform.isMacOS) return DevicePlatform.mac;
  if (Platform.isLinux) return DevicePlatform.linux;
  return DevicePlatform.windows;
}
