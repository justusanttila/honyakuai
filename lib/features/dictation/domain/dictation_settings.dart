import 'package:speech_input/speech_input.dart';

import '../../../core/language/languages.dart';

/// Who writes down what the user says: the device, or a service.
class DictationSettings {
  const DictationSettings({
    this.service,
    this.models = const {},
    this.language = Languages.english,
  });

  /// Reads the stored form. What isn't there or isn't known any more is as
  /// usual.
  factory DictationSettings.fromJson(Map<String, dynamic> json) {
    final saved = json['models'];
    return DictationSettings(
      service: OnlineDictationService.values
          .where((service) => service.id == json['service'])
          .firstOrNull,
      models: {
        if (saved is Map)
          for (final service in OnlineDictationService.values)
            service: ?OnlineDictationModel.fromJson(saved[service.id]),
      },
      language:
          languages
              .where((language) => language.$1 == json['language'])
              .firstOrNull
              ?.$1 ??
          Languages.english,
    );
  }

  /// The service the recording is sent to, which has nothing to do with the
  /// one that translates. Null while the device writes it down.
  final OnlineDictationService? service;

  /// The model chosen at each service, kept when another one is used.
  final Map<OnlineDictationService, OnlineDictationModel> models;

  /// The model of [service], once one is chosen.
  OnlineDictationModel? get model => models[service];

  /// What is spoken to a service, by its code in [Languages]. The device's
  /// model only knows English. A service is always told: left to find out,
  /// it takes an accent for another language.
  final String language;

  /// The languages to choose from. Chinese and Portuguese are one each, as
  /// the services tell languages apart and not how they are written.
  static final List<(String, String)> languages = [
    for (final language in Languages.all)
      if (!language.$1.contains('-')) language,
  ];

  /// [language] as the services know it.
  String get languageCode => switch (language) {
    'nb' => 'no',
    'fil' => 'tl',
    final code => code,
  };

  /// The same with some of it changed. The service, which can be null, is
  /// given as a function.
  DictationSettings copyWith({
    OnlineDictationService? Function()? service,
    Map<OnlineDictationService, OnlineDictationModel>? models,
    String? language,
  }) => DictationSettings(
    service: service == null ? this.service : service(),
    models: models ?? this.models,
    language: language ?? this.language,
  );

  Map<String, Object?> toJson() => {
    'service': ?service?.id,
    if (models.isNotEmpty)
      'models': {
        for (final MapEntry(:key, :value) in models.entries)
          key.id: value.toJson(),
      },
    'language': language,
  };
}
