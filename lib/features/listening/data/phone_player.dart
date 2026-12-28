import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../services/app_logger.dart';

/// What Android's player shows of the book being read.
typedef PhonePlayerView = ({
  String title,
  String book,
  bool playing,
  bool nextChapter,

  /// How far into the chapter the voice is and how long the chapter is, once
  /// known, and whether the voice is moving on just now.
  ({Duration at, Duration length})? progress,
  bool moving,
});

/// A button of the player, or of headphones. Android also presses them, such
/// as [pause] for a call.
enum PhonePlayerButton {
  play,
  pause,
  stop,
  previous,
  next,
  previousChapter,
  nextChapter,
}

/// Android's own player, in the notification drawer and on the lock screen.
/// While it is there, the app goes on reading out of view and with the
/// screen off (ListeningService.kt).
class PhonePlayer {
  PhonePlayer({required this.onPressed, required this.onSeek});

  static const channel = MethodChannel('honyakuai/listening');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final ValueChanged<PhonePlayerButton> onPressed;

  /// Called with the place in the chapter its bar was dragged to.
  final ValueChanged<Duration> onSeek;
  PhonePlayerView? _shown;

  /// The reader the buttons go to.
  static PhonePlayer? _owner;

  void show(PhonePlayerView view) {
    if (!supported) return;
    if (!identical(_owner, this)) {
      _owner = this;
      _shown = null;
      channel.setMethodCallHandler(_pressed);
    }
    if (_shown == view) return;
    _shown = view;
    unawaited(
      _send('show', {
        'title': view.title,
        'book': view.book,
        'playing': view.playing,
        'nextChapter': view.nextChapter,
        'at': view.progress?.at.inMilliseconds,
        'length': view.progress?.length.inMilliseconds,
        'moving': view.moving,
      }),
    );
  }

  /// Shows [picture] beside the title. Android takes the player's colours
  /// from it. When it is null it shows the app's own picture.
  void setCover(Uint8List? picture) {
    if (identical(_owner, this)) unawaited(_send('cover', picture));
  }

  void hide() {
    if (!identical(_owner, this)) return;
    _owner = null;
    _shown = null;
    unawaited(_send('hide'));
  }

  static Future<void> _pressed(MethodCall call) async {
    if (call.method == 'seek') {
      _owner?.onSeek(Duration(milliseconds: call.arguments as int));
      return;
    }
    final button = PhonePlayerButton.values
        .where((button) => button.name == call.method)
        .firstOrNull;
    if (button != null) _owner?.onPressed(button);
  }

  static Future<void> _send(String method, [Object? arguments]) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // No Android around it, as in tests.
    } on PlatformException catch (e) {
      // The voice reads on while the app is in view.
      AppLogger().w('Android did not show the player', error: e);
    }
  }
}
