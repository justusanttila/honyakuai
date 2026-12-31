import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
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
    ),
  },
);

/// A voice on the device that is done with a sentence when the test says so.
class _SlowEngine extends SpeechEngine {
  _SlowEngine([this.model = deviceSpeechModel]);

  final asked = <String, Completer<void>>{};
  var _making = 0;
  var most = 0;
  var closed = false;

  @override
  final SpeechModel model;

  @override
  bool get variesByTake => true;

  @override
  bool get stopsAtEllipsis => true;

  @override
  bool fits(String text, {required String voice}) => true;

  @override
  Future<SpeechAudio?> speak(
    String text, {
    required String voice,
    double speed = 1,
    int? steps,
    int take = 0,
  }) async {
    _making++;
    if (_making > most) most = _making;
    await (asked[text] = Completer()).future;
    _making--;
    return SpeechAudio(Float32List(2400), 24000);
  }

  @override
  Future<void> close() async => closed = true;
}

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
    });

    test('keep the favorites and the voices the user added', () {
      final own = const ListeningSettings()
          .withOwn('own-1', 'Grandpa')
          .copyWith(voice: 'own-1', favorites: {'own-1', 'hugh'});
      final back = stored(own.toJson());
      expect(back.voice, 'own-1');
      expect(back.deviceVoices.last.name, 'Grandpa');
      expect(back.favorites, {'own-1', 'hugh'});

      final without = stored(back.withoutOwn('own-1').toJson());
      expect(without.voice, 'tilly');
      expect(without.ownVoices, isEmpty);
      expect(without.favorites, {'hugh'});
    });

    test('keep the voices copied for Pocket apart from Phonon’s', () {
      betaForTesting = {'pocket'};
      addTearDown(() => betaForTesting = null);
      final copied = const ListeningSettings()
          .withOwn('own-1', 'Grandpa')
          .withCopied('copied-1', 'Me')
          .onDevice(SpeechModel.pocket)
          .copyWith(voice: 'copied-1', favorites: {'copied-1'});
      final back = stored(copied.toJson());
      expect(back.voice, 'copied-1');
      expect(back.addedVoices.map((v) => v.name), ['Me']);
      expect(back.isOnlyHere('copied-1'), isFalse);
      expect(back.isOnlyHere('own-1'), isTrue);
      expect(
        stored({
          'copiedVoices': [
            {'id': 'old', 'name': 'Of build 41'},
          ],
        }).isOnlyHere('old'),
        isTrue,
      );
      expect(back.onDevice(deviceSpeechModel).addedVoices.map((v) => v.name), [
        'Grandpa',
      ]);

      final without = stored(back.withoutOwn('copied-1').toJson());
      expect(without.voice, 'anna');
      expect(without.addedVoices, isEmpty);
      expect(without.favorites, isEmpty);
      expect(without.libraryVoices, isEmpty);
      expect(without.ownVoices, hasLength(1));
    });

    test('know the voice of each model on the device', () {
      betaForTesting = {'pocket'};
      addTearDown(() => betaForTesting = null);
      final pocket = const ListeningSettings(
        voice: 'hugh',
        speed: 1.2,
      ).withOwn('own-1', 'Grandpa').onDevice(SpeechModel.pocket);
      expect(pocket.voice, 'anna');
      expect(pocket.pace, 1);
      expect(pocket.deviceVoices.map((v) => v.id), isNot(contains('own-1')));
      final back = stored(pocket.copyWith(voice: 'alba').toJson());
      expect((back.device.id, back.voice), ('pocket', 'alba'));
      expect(back.ownWords?.id, 'pocket');
      final phonon = back.onDevice(deviceSpeechModel);
      expect((phonon.voice, phonon.pace), ('hugh', 1.2));
      expect(phonon.ownWords, isNull);
      expect(phonon.onDevice(SpeechModel.pocket).voice, 'alba');

      // A build without it reads with the usual one.
      betaForTesting = {};
      final public = stored(back.toJson());
      expect((public.device.id, public.voice), (deviceSpeechModel.id, 'tilly'));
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

    // A word written out another way is only new where it is said, and the
    // sentences keep their places in the text.
    await output.open(_online, spellings: {'two': 'too-oo'});
    final spelled = await output.read(text, _online).toList();
    expect(
      text.substring(spelled.last.start, spelled.last.end),
      'Two went out.',
    );
    expect(asked, hasLength(3));
    expect(asked.last['input'], 'toooo went out.');
    await output.open(_online);

    // What two people say at once is asked for once, in the same voice.
    asked.clear();
    expect(await output.read('""Yes!"" they said.', _online).length, 2);
    expect([
      for (final body in asked) (body['voice'], body['input']),
    ], unorderedEquals([('eve', '"Yes!"'), ('eve', 'they said.')]));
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

  test('another model on the device takes the place of the one before, and '
      'is given syllables as it needs them', () async {
    final engines = <_SlowEngine>[];
    final output = VoiceOutput(
      store: () => throw StateError('the engine is the test\'s'),
      apiKey: (_) async => null,
      openEngine: (model) async {
        expect(engines.every((engine) => engine.closed), isTrue);
        engines.add(_SlowEngine(model));
        return engines.last;
      },
    );
    Future<String> asked(ListeningSettings settings) async {
      await output.open(settings, spellings: {'omui': 'oh-moo-ee'});
      final read = output.read('Omui came in.', settings).first;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final MapEntry(:key, :value) = engines.last.asked.entries.single;
      value.complete();
      await read;
      return key;
    }

    const phonon = ListeningSettings();
    expect(await asked(phonon), 'ohmooee came in.');
    expect(
      await asked(phonon.onDevice(SpeechModel.pocket)),
      'oh-moo-ee came in.',
    );
    expect(engines.map((e) => e.model.id), [deviceSpeechModel.id, 'pocket']);
    await output.close();
    expect(engines.last.closed, isTrue);
  });

  test('the device makes one sentence at a time, also after a skip', () async {
    final engine = _SlowEngine();
    final output = VoiceOutput(
      store: () => throw StateError('the engine is the test\'s'),
      apiKey: (_) async => null,
      openEngine: (_) async => engine,
    );
    const settings = ListeningSettings();
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 5));

    await output.open(settings);
    final left = output.read('One came in.', settings).listen((_) {});
    await settle();
    unawaited(left.cancel());
    await output.open(settings);
    final next = output.read('Two went out.', settings).first;
    await settle();
    expect(engine.asked.keys, ['One came in.']);
    engine.asked['One came in.']!.complete();
    await settle();
    engine.asked['Two went out.']!.complete();
    await next;
    expect(engine.most, 1);
    await output.unload();
    expect(engine.closed, isTrue);
    // What it read lately needs no voice.
    await output.open(settings);
    await output.read('Two went out.', settings).first;
    expect(engine.asked, hasLength(2));
    engine.closed = false;
    await output.close();
    expect(engine.closed, isTrue);
  });
}
