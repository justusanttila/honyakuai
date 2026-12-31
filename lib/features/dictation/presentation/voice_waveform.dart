import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

/// Bars that follow the voice while it is recorded, the newest on the right,
/// so that the user sees they are heard. In silence they are dots.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.level,
    required this.color,
    required this.width,
    this.height = 24,
  });

  /// How loud it is right now, from 0 to 1.
  final ValueListenable<double> level;
  final Color color;
  final double width;
  final double height;

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  /// A new bar comes this often.
  static const _step = Duration(milliseconds: 70);

  final _bars = ValueNotifier<List<double>>(const []);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// The loudest since the last bar.
  double _peak = 0;

  @override
  void initState() {
    super.initState();
    widget.level.addListener(_hear);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(VoiceWaveform old) {
    super.didUpdateWidget(old);
    if (identical(old.level, widget.level)) return;
    old.level.removeListener(_hear);
    widget.level.addListener(_hear);
  }

  void _hear() => _peak = max(_peak, widget.level.value);

  void _tick(Duration now) {
    if (now - _last < _step) return;
    _last = now;
    final most = (widget.width / _WaveformPainter.pitch).floor();
    final bars = [..._bars.value, _peak];
    _bars.value = bars.length > most ? bars.sublist(bars.length - most) : bars;
    _peak = widget.level.value;
  }

  @override
  void dispose() {
    widget.level.removeListener(_hear);
    _ticker.dispose();
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.width, widget.height),
        painter: _WaveformPainter(_bars, widget.color),
      ),
    ),
  );
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.bars, this.color) : super(repaint: bars);

  final ValueListenable<List<double>> bars;
  final Color color;

  static const _bar = 2.5;

  /// From one bar to the next.
  static const pitch = 4.5;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _bar
      ..strokeCap = StrokeCap.round;
    final values = bars.value;
    final count = (size.width / pitch).floor();
    for (var i = 0; i < count; i++) {
      final at = values.length - 1 - i;
      // Squared, for syllables to stand out from each other.
      final half = at < 0
          ? 0.0
          : values[at] * values[at] * (size.height - _bar) / 2;
      final x = size.width - _bar / 2 - i * pitch;
      final middle = size.height / 2;
      // A line without length isn't drawn everywhere.
      canvas.drawLine(
        Offset(x, middle - max(half, 0.05)),
        Offset(x, middle + max(half, 0.05)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.bars != bars || old.color != color;
}
