import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lets one screen take the phone's volume buttons, on Android.
///
/// Flutter does not get the volume buttons; the activity catches them
/// natively (MainActivity.dispatchKeyEvent) while a screen holds them, so
/// the volume does not change, and reports each press here. Volume down
/// reports +1 and volume up -1. Holding a button does not repeat.
class VolumeKeys {
  VolumeKeys._();

  static const channel = MethodChannel('honyakuai/volume_keys');

  static Object? _owner;
  static void Function(int direction)? _onPress;

  /// Whether this platform can catch the volume buttons at all.
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Sends the volume buttons to [onPress] until [release]d by [owner].
  /// A later [take] by someone else replaces this one.
  static void take(Object owner, void Function(int direction) onPress) {
    if (!supported) return;
    final wasHeld = _owner != null;
    _owner = owner;
    _onPress = onPress;
    if (wasHeld) return;
    channel.setMethodCallHandler(_handle);
    _send(true);
  }

  /// Gives the volume buttons back to the system, if [owner] holds them.
  static void release(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _onPress = null;
    _send(false);
  }

  static Future<void> _handle(MethodCall call) async {
    if (call.method != 'press') return;
    final direction = call.arguments;
    if (direction is int) _onPress?.call(direction);
  }

  static Future<void> _send(bool enabled) async {
    try {
      await channel.invokeMethod<void>('setEnabled', enabled);
    } on MissingPluginException {
      // No activity to catch the buttons (tests, other embedders).
    } on PlatformException {
      // Same: the buttons stay with the system.
    }
  }
}
