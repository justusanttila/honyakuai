import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/listening/data/speech_output.dart';
import 'package:honyakuai/features/listening/domain/listening_settings.dart';
import 'package:read_aloud/read_aloud.dart';

const _model = OnlineSpeechModel(
  id: 'maker/voice',
  name: 'Voice',
  format: 'wav',
  speeds: (min: 0.5, max: 2),
  dollarsPerHour: 0.8,
);

const _online = ListeningSettings(
  service: OnlineSpeechService.venice,
  online: {
    OnlineSpeechService.venice: (
      model: _model,
      voice: SpeechVoice('eve', 'Eve'),
      crowd: ['ann', 'bob', 'cid'],
    ),
  },
);

void main() {
  group('the settings', () {
    ListeningSettings stored(Object json) => ListeningSettings.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );

    test('come back as they were stored', () {
      final back = stored(_online.toJson());
      expect(back.service, OnlineSpeechService.venice);
      expect(back.onlineVoice!.model.id, 'maker/voice');
      expect(back.onlineVoice!.model.speeds, (min: 0.5, max: 2.0));
      expect(back.onlineVoice!.voice.name, 'Eve');
      expect(back.crowd, ['ann', 'bob', 'cid']);
    });

    test('remember whether a pause goes back, which it does at first', () {
      expect(stored(_online.toJson()).goesBack, isTrue);
      final settings = _online.copyWith(goesBack: false);
      expect(stored(settings.toJson()).goesBack, isFalse);
    });

    test('of before there were services still hold', () {
      final old = stored({'voice': 'hugh', 'speed': 1.2});
      expect((old.voice, old.speed, old.service), ('hugh', 1.2, null));
    });

    test('with a voice of Kokoro’s start with the first of now', () {
      final old = stored({'voice': 'bf_emma', 'asksAi': true});
      expect(old.voice, 'tilly');
      expect(old.crowd, hasLength(3));
    });

    test('keep the favorites and the voices the user added', () {
      final own = const ListeningSettings()
          .withOwn('own-1', 'Grandpa')
          .copyWith(voice: 'own-1', favorites: {'own-1', 'hugh'});
      final back = stored(own.toJson());
      expect(back.voice, 'own-1');
      expect(back.deviceVoices.last.name, 'Grandpa');
      expect(back.favorites, {'own-1', 'hugh'});
      expect(back.crowd, hasLength(3));

      final without = stored(back.withoutOwn('own-1').toJson());
      expect(without.voice, 'tilly');
      expect(without.ownVoices, isEmpty);
      expect(without.favorites, {'hugh'});
    });

    test('of a service that is gone fall back on the device', () {
      expect(stored({'service': 'gone', 'online': 3}).service, isNull);
    });
  });

  test('a service is asked once for a sentence heard twice', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final asked = <Map<String, dynamic>>[];
    final keys = <String?>[];
    server.listen((request) async {
      keys.add(request.headers.value('authorization'));
      asked.add(jsonDecode(await utf8.decodeStream(request)));
      request.response.add(
        wavBytes(
          SpeechAudio(Float32List(2400)..fillRange(0, 2400, 0.5), 24000),
        ),
      );
      await request.response.close();
    });
    final output = VoiceOutput(
      store: () => throw StateError('nothing is read on the device'),
      apiKey: (service) async => 'key of ${service.id}',
      connect: (service, model, {required apiKey}) => OnlineSpeech(
        service,
        model,
        apiKey: apiKey,
        address: 'http://127.0.0.1:${server.port}/',
      ),
    );
    const text = 'One came in.\nTwo went out.';
    await output.open(_online);
    expect(await output.read(text, _online).length, 2);
    expect(keys.toSet(), {'Bearer key of venice'});
    expect(
      [for (final body in asked) body['input']],
      ['One came in.', 'Two went out.'],
    );

    await output.open(_online);
    expect(await output.read(text, _online).length, 2);
    expect(asked, hasLength(2));

    // What two people say at once is read by two others.
    asked.clear();
    expect(await output.read('""Yes!"" they said.', _online).length, 2);
    expect(
      [for (final body in asked) (body['voice'], body['input'])],
      unorderedEquals([
        ('ann', '"Yes!"'),
        ('bob', '"Yes!"'),
        ('eve', 'they said.'),
      ]),
    );
    await output.close();
  });

  test('says what is missing without a key', () async {
    final output = VoiceOutput(
      store: () => throw StateError('nothing is read on the device'),
      apiKey: (_) async => null,
    );
    await expectLater(
      output.open(_online),
      throwsA(
        isA<OnlineSpeechError>().having(
          (e) => '$e',
          'message',
          contains('Venice'),
        ),
      ),
    );
  });
}
