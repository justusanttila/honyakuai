import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which cloud this build syncs through, from `--dart-define`s. `cloud.json`
/// holds the anttila.dev account's project (the one Slugger and ChapterAI
/// use), and the build workflow passes it:
///
///     flutter run --dart-define-from-file=cloud.json
///
/// Without them the build has no sync, and every book stays on the device.
class CloudConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');

  /// The project's publishable key. Never a secret key: the app ships with
  /// it.
  static const key = String.fromEnvironment('SUPABASE_KEY');

  static bool get isConfigured => url.isNotEmpty && key.isNotEmpty;

  /// The app's schema on the shared cloud, which also names its keys on
  /// this device.
  static const app = 'honyakuai';

  /// The account page on the web, where the account's cloud space is shown
  /// with each app's part.
  static final accountPage = Uri.parse('https://anttila.dev/account');
}

/// Whether this build can sync, as a provider so tests can turn it on.
final cloudConfiguredProvider = Provider<bool>(
  (ref) => CloudConfig.isConfigured,
);
