import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/listening/domain/listening_settings.dart';
import 'package:honyakuai/features/listening/listening_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('favorites of an earlier build go to the library, but the user’s own '
      'voices stay on the device', () async {
    SharedPreferences.setMockInitialValues({
      ListeningSettingsNotifier.key: jsonEncode(
        const ListeningSettings()
            .withOwn('own-1', 'Grandpa')
            .copyWith(favorites: {'own-1', 'hugh'})
            .toJson(),
      ),
    });
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);
    container.listen(favoriteVoicesProvider, (_, _) {});
    Future<void> expectFavorites(Set<String> favorites) async {
      for (var i = 0; i < 200; i++) {
        if (setEquals(container.read(favoriteVoicesProvider), favorites)) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(container.read(favoriteVoicesProvider), favorites);
    }

    // They may be shown a moment before they have moved.
    await db.favoriteVoicesDao.watchAll().firstWhere((all) => all.isNotEmpty);
    await expectFavorites({'own-1', 'hugh'});
    expect(await db.favoriteVoicesDao.watchAll().first, {'hugh'});
    while (container.read(listeningSettingsProvider).favorites.length > 1) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(container.read(listeningSettingsProvider).favorites, {'own-1'});

    final settings = container.read(listeningSettingsProvider.notifier);
    await settings.favor('own-1', favorite: false);
    await settings.favor('hugh', favorite: false);
    await settings.favor('tilly', favorite: true);
    await expectFavorites({'tilly'});
    expect(container.read(listeningSettingsProvider).favorites, isEmpty);
  });
}
