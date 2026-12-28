import 'package:read_aloud/read_aloud.dart';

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
    this.voice = 'af_heart',
    this.speed = 1,
    this.service,
    this.online = const {},
    this.asksAi,
    this.goesBack = true,
  });

  /// Reads the stored form. What isn't there or isn't known any more is as
  /// usual, so older settings still hold.
  factory ListeningSettings.fromJson(Map<String, dynamic> json) {
    const usual = ListeningSettings();
    final speed = json['speed'];
    final saved = json['online'];
    return ListeningSettings(
      voice:
          SpeechModel.kokoro.voices
              .where((voice) => voice.id == json['voice'])
              .firstOrNull
              ?.id ??
          usual.voice,
      speed: speed is num
          ? speed.toDouble().clamp(minListeningSpeed, maxListeningSpeed)
          : usual.speed,
      service: OnlineSpeechService.values
          .where((service) => service.id == json['service'])
          .firstOrNull,
      asksAi: json['asksAi'] is bool ? json['asksAi'] as bool : null,
      goesBack: json['goesBack'] != false,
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

  /// The voice on the device. Kokoro's best, by its makers' own grades,
  /// unless another was chosen.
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
      ? crowdFor(SpeechModel.kokoro.voices, voice)
      : onlineVoice?.crowd ?? const [];

  /// Whether the AI is asked how unknown words are said: without a question
  /// each time, or never. Null asks the user.
  final bool? asksAi;

  /// Whether the voice starts the sentence again after a pause, instead of
  /// going on in the middle of it.
  final bool goesBack;

  /// The same with some of it changed. The two that can be null are given as
  /// functions.
  ListeningSettings copyWith({
    String? voice,
    double? speed,
    OnlineSpeechService? Function()? service,
    Map<OnlineSpeechService, OnlineVoice>? online,
    bool? Function()? asksAi,
    bool? goesBack,
  }) => ListeningSettings(
    voice: voice ?? this.voice,
    speed: speed ?? this.speed,
    service: service == null ? this.service : service(),
    online: online ?? this.online,
    asksAi: asksAi == null ? this.asksAi : asksAi(),
    goesBack: goesBack ?? this.goesBack,
  );

  Map<String, Object?> toJson() => {
    'voice': voice,
    'speed': speed,
    'service': ?service?.id,
    'asksAi': ?asksAi,
    if (!goesBack) 'goesBack': false,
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
