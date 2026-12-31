import 'package:read_aloud/read_aloud.dart';

import '../../../core/beta.dart';

/// The model that makes the voices on the device unless another is chosen, and
/// the only one that takes voices of the user's own. The compressed one sounds
/// the same as the full one and is half the download.
const deviceSpeechModel = SpeechModel.phononCompressed;

/// Parts of listening that are being tried out, asked about with [isBeta].
enum ListeningBeta { pocket }

/// The models that this build can read with on the device, the usual one
/// first.
List<SpeechModel> get deviceSpeechModels => [
  deviceSpeechModel,
  if (isBeta(ListeningBeta.pocket)) SpeechModel.pocket,
];

/// What the user knows [model] by.
String deviceModelName(SpeechModel model) =>
    model.id == deviceSpeechModel.id ? 'Phonon' : model.name;
