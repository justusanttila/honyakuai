import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderContainer> containerWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    return ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
    ]);
  }

  test('follows the system when nothing is saved', () async {
    final container = await containerWith({});
    expect(container.read(themeModeProvider), ThemeMode.system);
  });

  test('opens in the saved mode', () async {
    final container = await containerWith({'theme_mode': 'dark'});
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });

  test('saves a new choice', () async {
    final container = await containerWith({});
    container.read(settingsAutoSaveProvider);
    container.read(themeModeProvider.notifier).state = ThemeMode.light;
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'light');
  });
}
