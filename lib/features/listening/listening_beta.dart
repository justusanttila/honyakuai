import '../../core/beta.dart';

/// Reading books aloud, asked about with [isBeta].
enum ListeningBeta { listening }

/// Whether this build can read books aloud.
bool get listeningInBuild => isBeta(ListeningBeta.listening);
