import '../../core/beta.dart';

/// Speaking instead of typing, asked about with [isBeta].
enum DictationBeta { dictation }

/// Whether this build can write down what the user says.
bool get dictationInBuild => isBeta(DictationBeta.dictation);
