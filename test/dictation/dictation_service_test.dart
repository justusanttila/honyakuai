import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/dictation/dictation_providers.dart';
import 'package:honyakuai/features/dictation/domain/dictation_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_input/speech_input.dart';

const _whisper = OnlineDictationModel(id: 'whisper', name: 'Whisper');
const _other = OnlineDictationModel(id: 'other', name: 'Other');

/// Says what it was opened with.
class _Service implements SpeechRecognizer {
  _Service(this.name, this.key);

  final String name;
  final FutureOr<String> Function() key;
  bool isOpen = true;

  @override
  bool get writesAlong => false;

  @override
  Future<String> write(Float32List samples) async => '$name ${await key()}';

  @override
  Future<void> close() async => isOpen = false;
}

class _Microphone implements Microphone {
  @override
  Future<bool> isAllowed() async => true;

  @override
  Future<Stream<Uint8List>> start() async => Stream.value(Uint8List(3200));

  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a recording goes to the service, model and key of that moment',
    () async {
      SharedPreferences.setMockInitialValues({
        DictationSettingsNotifier.key: jsonEncode(
          const DictationSettings(
            service: OnlineDictationService.venice,
            models: {OnlineDictationService.venice: _whisper},
            language: 'nb',
          ).toJson(),
        ),
      });
      FlutterSecureStorage.setMockInitialValues({});
      final opened = <_Service>[];
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          microphoneProvider.overrideWithValue(_Microphone()),
          onlineRecognizerProvider.overrideWithValue((
            service,
            model, {
            required apiKey,
            language,
          }) {
            final made = _Service(
              '${service.id} ${model.id} $language',
              apiKey,
            );
            opened.add(made);
            return made;
          }),
        ],
      );
      addTearDown(container.dispose);
      final keys = container.read(settingsServiceProvider);
      await keys.setApiKeyFor('venice', 'one');
      final dictation = container.read(dictationProvider);
      expect(await dictation.record(container), 'venice whisper no one');
      await keys.setApiKeyFor('venice', 'two');
      expect(await dictation.record(container), 'venice whisper no two');
      expect(opened, hasLength(1));

      container
          .read(dictationSettingsProvider.notifier)
          .choose(OnlineDictationService.venice, _other);
      await pumpEventQueue();
      expect(opened.single.isOpen, isFalse);
      expect(await dictation.record(container), 'venice other no two');
    },
  );

  test('settings that are damaged or from a later build are the usual', () {
    final settings = DictationSettings.fromJson({
      'service': 'another',
      'models': {'venice': 3, 'openrouter': _whisper.toJson()},
      'language': 'xx',
    });
    expect(settings.service, isNull);
    expect(settings.models.keys, [OnlineDictationService.openRouter]);
    expect(settings.language, 'en');
  });
}
