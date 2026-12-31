import 'package:read_aloud/read_aloud.dart';

import 'device_models.dart';

export 'device_models.dart';

/// A voice that a service makes, with what is needed to ask for it.
typedef OnlineVoice = ({OnlineSpeechModel model, SpeechVoice voice});

/// Who reads, and how fast.
class ListeningSettings {
  const ListeningSettings({
    this.voice = 'tilly',
    this.device = deviceSpeechModel,
    this.otherVoices = const {},
    this.speed = 1,
    this.service,
    this.online = const {},
    this.goesBack = true,
    this.ownVoices = const [],
    this.copiedVoices = const [],
    this.libraryVoices = const {},
    this.favorites = const {},
  });

  /// Reads the stored form. What isn't there or isn't known any more is as
  /// usual, so older settings still hold.
  factory ListeningSettings.fromJson(Map<String, dynamic> json) {
    const usual = ListeningSettings();
    final speed = json['speed'];
    final saved = json['online'];
    final favorites = json['favorites'];
    final inLibrary = json['libraryVoices'];
    List<SpeechVoice> added(
      String key,
      SpeechVoice Function(String id, String name) voiceOf,
    ) => [
      if (json[key] case final List voices)
        for (final voice in voices)
          if (voice case {'id': final String id, 'name': final String name})
            voiceOf(id, name),
    ];
    final own = added('ownVoices', _ownVoice);
    final copied = added('copiedVoices', _copiedVoice);
    final device =
        deviceSpeechModels
            .where((model) => model.id == json['device'])
            .firstOrNull ??
        usual.device;
    final others = json['otherVoices'];
    return ListeningSettings(
      device: device,
      voice:
          _voicesOf(
            device,
            own,
            copied,
          ).where((voice) => voice.id == json['voice']).firstOrNull?.id ??
          _usualVoice(device),
      otherVoices: {
        if (others is Map)
          for (final MapEntry(:key, :value) in others.entries)
            if ((key, value) case (final String model, final String voice))
              model: voice,
      },
      speed: speed is num
          ? speed.toDouble().clamp(minListeningSpeed, maxListeningSpeed)
          : usual.speed,
      service: OnlineSpeechService.values
          .where((service) => service.id == json['service'])
          .firstOrNull,
      goesBack: json['goesBack'] != false,
      ownVoices: own,
      copiedVoices: copied,
      libraryVoices: {if (inLibrary is List) ...inLibrary.whereType<String>()},
      favorites: {if (favorites is List) ...favorites.whereType<String>()},
      online: {
        if (saved is Map)
          for (final service in OnlineSpeechService.values)
            if (saved[service.id] case {
              'model': final Object model,
              'voice': final String id,
              'name': final String name,
            })
              if (OnlineSpeechModel.fromJson(model) case final model?)
                service: (model: model, voice: SpeechVoice(id, name)),
      },
    );
  }

  /// The voice on the device, one of [device]'s.
  final String voice;

  /// The model that makes the voice on the device.
  final SpeechModel device;

  /// The voices last used of the models other than [device], by their ids.
  final Map<String, String> otherVoices;

  /// 1 is the voice's own pace.
  final double speed;

  /// The speed the voice reads at: [speed], unless it has only its own.
  double get pace => service == null && !device.hasSpeed ? 1 : speed;

  /// The service that makes the voice, which has nothing to do with the one
  /// that translates. Null while the device does it.
  final OnlineSpeechService? service;

  /// The voice chosen at each service, kept when another one is used.
  final Map<OnlineSpeechService, OnlineVoice> online;

  /// The voice of [service], once one is chosen.
  OnlineVoice? get onlineVoice => online[service];

  /// Whether the voice starts the sentence again after a pause, instead of
  /// going on in the middle of it.
  final bool goesBack;

  /// The voices the user added to those of [deviceSpeechModel]. Their files
  /// are on this device only.
  final List<SpeechVoice> ownVoices;

  /// The voices copied from recordings that [SpeechModel.pocket] can read with
  /// on this device.
  final List<SpeechVoice> copiedVoices;

  /// The ids of those among [copiedVoices] that the library has, so that they
  /// are on the user's other devices too. Those that build 41 copied are only
  /// here.
  final Set<String> libraryVoices;

  /// Those the user added to the voices of [device].
  List<SpeechVoice> get addedVoices =>
      _addedTo(device, ownVoices, copiedVoices);

  /// Whether the user added the voice [id] and it is on this device only.
  bool isOnlyHere(String id) =>
      !libraryVoices.contains(id) &&
      [...ownVoices, ...copiedVoices].any((voice) => voice.id == id);

  /// The ids of those among the added voices that come first in the lists. The
  /// others are in the library, which syncs them; earlier builds kept all of
  /// them here.
  final Set<String> favorites;

  /// All that [device] can read with.
  List<SpeechVoice> get deviceVoices =>
      _voicesOf(device, ownVoices, copiedVoices);

  static List<SpeechVoice> _voicesOf(
    SpeechModel model,
    List<SpeechVoice> own,
    List<SpeechVoice> copied,
  ) => [...model.voices, ..._addedTo(model, own, copied)];

  static List<SpeechVoice> _addedTo(
    SpeechModel model,
    List<SpeechVoice> own,
    List<SpeechVoice> copied,
  ) => model.id == deviceSpeechModel.id
      ? own
      : model.copiesVoices
      ? copied
      : const [];

  static String _usualVoice(SpeechModel model) =>
      model.id == deviceSpeechModel.id
      ? const ListeningSettings().voice
      // The one most like it.
      : (model.voices.where((voice) => voice.id == 'anna').firstOrNull ??
                model.voices.first)
            .id;

  /// With [model] making the voice on the device, in the one of its voices
  /// that was used last.
  ListeningSettings onDevice(SpeechModel model) {
    if (model.id == device.id) return this;
    final last = otherVoices[model.id];
    return copyWith(
      device: model,
      voice:
          _voicesOf(
            model,
            ownVoices,
            copiedVoices,
          ).any((voice) => voice.id == last)
          ? last
          : _usualVoice(model),
      otherVoices: {...otherVoices, device.id: voice}..remove(model.id),
    );
  }

  /// The model whose words are kept apart from those of the other voices,
  /// if it is the one that reads.
  SpeechModel? get ownWords =>
      service == null && device.id != deviceSpeechModel.id ? device : null;

  /// With the voice [name] added as [id].
  ListeningSettings withOwn(String id, String name) =>
      copyWith(ownVoices: [...ownVoices, _ownVoice(id, name)]);

  /// With the voice [name], which the library has as [id].
  ListeningSettings withCopied(String id, String name) => copyWith(
    copiedVoices: [
      for (final voice in copiedVoices)
        if (voice.id != id) voice,
      _copiedVoice(id, name),
    ],
    libraryVoices: {...libraryVoices, id},
  );

  /// Without the voice [id] the user added. Its place is taken by the usual
  /// one.
  ListeningSettings withoutOwn(String id) => copyWith(
    voice: voice == id ? _usualVoice(device) : null,
    ownVoices: [
      for (final voice in ownVoices)
        if (voice.id != id) voice,
    ],
    copiedVoices: [
      for (final voice in copiedVoices)
        if (voice.id != id) voice,
    ],
    libraryVoices: {...libraryVoices}..remove(id),
    favorites: {...favorites}..remove(id),
  );

  static SpeechVoice _ownVoice(String id, String name) =>
      SpeechVoice(id, name, description: 'Your own voice');

  static SpeechVoice _copiedVoice(String id, String name) =>
      SpeechVoice(id, name, description: 'Copied from a recording');

  /// The same with some of it changed. The service, which can be null, is
  /// given as a function.
  ListeningSettings copyWith({
    String? voice,
    SpeechModel? device,
    Map<String, String>? otherVoices,
    double? speed,
    OnlineSpeechService? Function()? service,
    Map<OnlineSpeechService, OnlineVoice>? online,
    bool? goesBack,
    List<SpeechVoice>? ownVoices,
    List<SpeechVoice>? copiedVoices,
    Set<String>? libraryVoices,
    Set<String>? favorites,
  }) => ListeningSettings(
    voice: voice ?? this.voice,
    device: device ?? this.device,
    otherVoices: otherVoices ?? this.otherVoices,
    speed: speed ?? this.speed,
    service: service == null ? this.service : service(),
    online: online ?? this.online,
    goesBack: goesBack ?? this.goesBack,
    ownVoices: ownVoices ?? this.ownVoices,
    copiedVoices: copiedVoices ?? this.copiedVoices,
    libraryVoices: libraryVoices ?? this.libraryVoices,
    favorites: favorites ?? this.favorites,
  );

  Map<String, Object?> toJson() => {
    'voice': voice,
    if (device.id != deviceSpeechModel.id) 'device': device.id,
    if (otherVoices.isNotEmpty) 'otherVoices': otherVoices,
    'speed': speed,
    'service': ?service?.id,
    if (!goesBack) 'goesBack': false,
    if (favorites.isNotEmpty) 'favorites': [...favorites],
    for (final (key, voices) in [
      ('ownVoices', ownVoices),
      ('copiedVoices', copiedVoices),
    ])
      if (voices.isNotEmpty)
        key: [
          for (final voice in voices) {'id': voice.id, 'name': voice.name},
        ],
    if (libraryVoices.isNotEmpty) 'libraryVoices': [...libraryVoices],
    if (online.isNotEmpty)
      'online': {
        for (final MapEntry(:key, value: (:model, :voice)) in online.entries)
          key.id: {
            'model': model.toJson(),
            'voice': voice.id,
            'name': voice.name,
          },
      },
  };
}

const minListeningSpeed = 0.7;
const maxListeningSpeed = 1.6;
