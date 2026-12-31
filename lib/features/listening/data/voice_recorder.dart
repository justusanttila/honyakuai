import 'dart:async';
import 'dart:typed_data';

import 'package:read_aloud/read_aloud.dart';
import 'package:record/record.dart';

/// Records whoever's voice is copied. Tests stand in for it.
abstract class VoiceRecorder {
  /// Whether the user lets the app use the microphone, asking them if they
  /// weren't yet.
  Future<bool> isAllowed();

  Future<void> start();

  /// Ends the recording and gives what was heard.
  Future<SpeechAudio> stop();
}

/// Hears with the device's own microphone, also when a headset is on: over
/// Bluetooth a voice sounds as on the phone, and the copy would too. The
/// recording is only ever in memory.
class DeviceVoiceRecorder implements VoiceRecorder {
  static const _sampleRate = 44100;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _sound;
  BytesBuilder _heard = BytesBuilder();

  AudioRecorder get _open => _recorder ??= AudioRecorder();

  @override
  Future<bool> isAllowed() => _open.hasPermission();

  @override
  Future<void> start() async {
    _heard = BytesBuilder();
    final sound = await _open.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
        androidConfig: AndroidRecordConfig(manageBluetooth: false),
        iosConfig: IosRecordConfig(
          categoryOptions: [
            IosAudioCategoryOption.defaultToSpeaker,
            IosAudioCategoryOption.allowBluetoothA2DP,
          ],
        ),
      ),
    );
    _sound = sound.listen(_heard.add, onError: (_) {});
  }

  @override
  Future<SpeechAudio> stop() async {
    final recorder = _recorder;
    _recorder = null;
    try {
      await recorder?.stop();
    } finally {
      await _sound?.cancel();
      _sound = null;
      await recorder?.dispose();
    }
    return speechOfPcm(_heard.takeBytes(), _sampleRate);
  }
}

/// The sound in [bytes], samples of 16 bits with the lower half first.
SpeechAudio speechOfPcm(Uint8List bytes, int sampleRate) {
  final data = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return SpeechAudio(samples, sampleRate);
}
