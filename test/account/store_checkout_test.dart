import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/cloud/supabase_cloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient client;
  late SupabaseCloud cloud;

  setUp(() {
    client = SupabaseClient('http://localhost:1', 'key');
    cloud = SupabaseCloud(client, appSchema: 'honyakuai');
  });
  tearDown(() => client.dispose());

  test('a build from Google Play or the App Store, on a Mac too, sells '
      'Anttila Sync and extra space in that store', () {
    for (final (distribution, store) in [
      (Distribution.googlePlay, PlanStore.googlePlay),
      (Distribution.appStore, PlanStore.appStore),
      (Distribution.macAppStore, PlanStore.appStore),
    ]) {
      final checkout = honyakuStoreCheckout(cloud, distribution);
      expect(checkout?.store, store, reason: '$distribution');
      expect(checkout?.appId, 'dev.anttila.honyakuai');
      expect(checkout?.products, {SyncPlan.sync: 'dev.anttila.honyakuai.sync'});
      expect(checkout?.spaceProducts, {
        5: 'dev.anttila.honyakuai.space',
        10: 'dev.anttila.honyakuai.space10',
        20: 'dev.anttila.honyakuai.space20',
      });
    }
  });

  test('other builds sell nothing in a store', () {
    for (final distribution in [
      Distribution.direct,
      Distribution.microsoftStore,
      Distribution.flatpak,
      Distribution.snap,
    ]) {
      expect(
        honyakuStoreCheckout(cloud, distribution),
        isNull,
        reason: '$distribution',
      );
    }
  });
}
