/// The voice that reads and how fast: 1 is its own pace.
typedef ListeningSettings = ({String voice, double speed});

const minListeningSpeed = 0.7;
const maxListeningSpeed = 1.6;

/// Kokoro's best voice, by its makers' own grades.
const ListeningSettings usualListening = (voice: 'af_heart', speed: 1);
