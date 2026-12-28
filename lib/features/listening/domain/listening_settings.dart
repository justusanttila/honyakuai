import 'package:read_aloud/read_aloud.dart';

/// The model that makes the voices on the device. The compressed one sounds
/// the same as the full one and is half the download.
const deviceSpeechModel = SpeechModel.phononCompressed;

/// A voice that a service makes, with what is needed to ask for it, and the
/// others that read with it what several people say at once.
typedef OnlineVoice = ({
  OnlineSpeechModel model,
  SpeechVoice voice,
  List<String> crowd,
});

/// Who reads, and how fast.
class ListeningSettings {
  const ListeningSettings({
    this.voice = 'tilly',
    this.speed = 1,
    this.service,
    this.online = const {},
    this.goesBack = true,
    this.ownVoices = const [],
    this.favorites = const {},
  });

  /// Reads the stored form. What isn't there or isn't known any more is as
  /// usual, so older settings still hold.
  factory ListeningSettings.fromJson(Map<String, dynamic> json) {
    const usual = ListeningSettings();
    final speed = json['speed'];
    final saved = json['online'];
    final favorites = json['favorites'];
    final own = [
      if (json['ownVoices'] case final List voices)
        for (final voice in voices)
          if (voice case {'id': final String id, 'name': final String name})
            _ownVoice(id, name),
    ];
    return ListeningSettings(
      voice:
          [
            ...deviceSpeechModel.voices,
            ...own,
          ].where((voice) => voice.id == json['voice']).firstOrNull?.id ??
          usual.voice,
      speed: speed is num
          ? speed.toDouble().clamp(minListeningSpeed, maxListeningSpeed)
          : usual.speed,
      service: OnlineSpeechService.values
          .where((service) => service.id == json['service'])
          .firstOrNull,
      goesBack: json['goesBack'] != false,
      ownVoices: own,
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
                service: (
                  model: model,
                  voice: SpeechVoice(id, name),
                  crowd: [
                    if (saved[service.id] case {'crowd': final List crowd})
                      ...crowd.whereType<String>(),
                  ],
                ),
      },
    );
  }

  /// The voice on the device.
  final String voice;

  /// 1 is the voice's own pace.
  final double speed;

  /// The service that makes the voice, which has nothing to do with the one
  /// that translates. Null while the device does it.
  final OnlineSpeechService? service;

  /// The voice chosen at each service, kept when another one is used.
  final Map<OnlineSpeechService, OnlineVoice> online;

  /// The voice of [service], once one is chosen.
  OnlineVoice? get onlineVoice => online[service];

  /// The voices that together read what several people say at once.
  List<String> get crowd => service == null
      ? crowdFor(deviceSpeechModel.voices, voice)
      : onlineVoice?.crowd ?? const [];

  /// Whether the voice starts the sentence again after a pause, instead of
  /// going on in the middle of it.
  final bool goesBack;

  /// The voices the user added to those of [deviceSpeechModel]. Their files
  /// are on this device only.
  final List<SpeechVoice> ownVoices;

  /// The ids of the voices that come first in the lists, whoever makes them.
  final Set<String> favorites;

  /// All that the device can read with.
  List<SpeechVoice> get deviceVoices => [
    ...deviceSpeechModel.voices,
    ...ownVoices,
  ];

  /// With the voice [name] added as [id].
  ListeningSettings withOwn(String id, String name) =>
      copyWith(ownVoices: [...ownVoices, _ownVoice(id, name)]);

  /// Without the voice [id] the user added. Its place is taken by the usual
  /// one.
  ListeningSettings withoutOwn(String id) => copyWith(
    voice: voice == id ? const ListeningSettings().voice : null,
    ownVoices: [
      for (final voice in ownVoices)
        if (voice.id != id) voice,
    ],
    favorites: {...favorites}..remove(id),
  );

  static SpeechVoice _ownVoice(String id, String name) =>
      SpeechVoice(id, name, description: 'Your own voice');

  /// The same with some of it changed. The service, which can be null, is
  /// given as a function.
  ListeningSettings copyWith({
    String? voice,
    double? speed,
    OnlineSpeechService? Function()? service,
    Map<OnlineSpeechService, OnlineVoice>? online,
    bool? goesBack,
    List<SpeechVoice>? ownVoices,
    Set<String>? favorites,
  }) => ListeningSettings(
    voice: voice ?? this.voice,
    speed: speed ?? this.speed,
    service: service == null ? this.service : service(),
    online: online ?? this.online,
    goesBack: goesBack ?? this.goesBack,
    ownVoices: ownVoices ?? this.ownVoices,
    favorites: favorites ?? this.favorites,
  );

  Map<String, Object?> toJson() => {
    'voice': voice,
    'speed': speed,
    'service': ?service?.id,
    if (!goesBack) 'goesBack': false,
    if (favorites.isNotEmpty) 'favorites': [...favorites],
    if (ownVoices.isNotEmpty)
      'ownVoices': [
        for (final voice in ownVoices) {'id': voice.id, 'name': voice.name},
      ],
    if (online.isNotEmpty)
      'online': {
        for (final MapEntry(:key, value: (:model, :voice, :crowd))
            in online.entries)
          key.id: {
            'model': model.toJson(),
            'voice': voice.id,
            'name': voice.name,
            if (crowd.isNotEmpty) 'crowd': crowd,
          },
      },
  };
}

const minListeningSpeed = 0.7;
const maxListeningSpeed = 1.6;
