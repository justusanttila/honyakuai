import 'package:read_aloud/read_aloud.dart';

/// What a voice can be looked for by, besides its name.
enum VoiceTag {
  yours('Yours', _whose),
  uk('UK', _accent),
  us('US', _accent),
  female('Female', _kind),
  male('Male', _kind),
  character('Character', _kind);

  const VoiceTag(this.label, this.group);

  final String label;

  /// Only one tag of a group is on at a time: no voice has two of them.
  final int group;

  static const _accent = 0;
  static const _kind = 1;
  static const _whose = 2;

  /// The voices say it after their name: "Tilly, UK female". Those the user
  /// copied or added have it in their ids.
  bool isOf(SpeechVoice voice) => this == yours
      ? voice.id.startsWith('copied-') || voice.id.startsWith('own-')
      : voice.name.contains(',') &&
            voice.name.split(',').last.toLowerCase().split(' ').contains(name);
}

/// [voices] from A to Z.
List<SpeechVoice> byName(Iterable<SpeechVoice> voices) =>
    [...voices]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
