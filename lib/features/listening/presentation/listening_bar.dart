import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:speech_input/speech_input.dart';

import '../../dictation/presentation/voice_waveform.dart';
import '../../reader/presentation/reader_settings.dart';
import '../domain/book_listening.dart';

/// The voice's buttons, floating over the bottom of the page for as long as
/// the voice is on. Its outline curves round the play button, which stands
/// out above and below.
class ListeningBar extends StatelessWidget {
  const ListeningBar({
    super.key,
    required this.listening,
    required this.colors,
    required this.onToggle,
    required this.onPrevious,
    required this.onNext,
    required this.onSettings,
    this.wayBack,
    this.microphone,
  });

  final BookListening listening;
  final ReaderColors colors;
  final VoidCallback onToggle;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSettings;

  /// The arrow to the page the voice is on, while another one is shown:
  /// whether that page is before the one shown, and what takes it there.
  final ({bool isBefore, VoidCallback onPressed})? wayBack;

  /// The button that asks about the page aloud, where there is one.
  final Widget? microphone;

  /// From the top of the curve over the play button to the bottom of the one
  /// under it.
  static const height = 84.0;

  /// How far that curve stands out under the rest of the bar.
  static const curveUnder = (height - _BarShape._barHeight) / 2;

  /// Just the room its buttons need, three on each side of the play button,
  /// so that it covers little of the page.
  static const _maxWidth = 344.0;

  @override
  Widget build(BuildContext context) {
    Widget button(String tooltip, Widget icon, VoidCallback onPressed) =>
        IconButton(
          tooltip: tooltip,
          icon: icon,
          color: colors.muted,
          onPressed: onPressed,
        );
    // The middle place is kept while it is empty, so that the others stay
    // where they are when the arrow comes and goes.
    Widget side(Widget first, Widget? middle, Widget last) => Expanded(
      child: Row(
        children: [
          Expanded(child: first),
          Expanded(child: middle ?? const SizedBox.shrink()),
          Expanded(child: last),
        ],
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: SizedBox(
        height: height,
        child: Material(
          color: colors.bar,
          elevation: 3,
          shadowColor: Colors.black54,
          shape: _BarShape(
            side: BorderSide(color: colors.muted.withValues(alpha: 0.35)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                side(
                  button('Voice and speed', const Icon(Icons.tune), onSettings),
                  switch (wayBack) {
                    (:final isBefore, :final onPressed) => button(
                      'Back to where the voice was',
                      Icon(isBefore ? Icons.arrow_back : Icons.arrow_forward),
                      onPressed,
                    ),
                    null => null,
                  },
                  button(
                    'Previous sentence',
                    const Icon(Icons.replay, size: 28),
                    onPrevious,
                  ),
                ),
                SizedBox(
                  width: height,
                  child: Center(child: _playButton(context)),
                ),
                side(
                  button(
                    'Next sentence',
                    Transform.flip(
                      flipX: true,
                      child: const Icon(Icons.replay, size: 28),
                    ),
                    onNext,
                  ),
                  microphone,
                  button(
                    'Stop reading aloud',
                    const Icon(Icons.close),
                    listening.stop,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _playButton(BuildContext context) {
    // While a voice is tried the book waits.
    final trying = listening.isTrying;
    final preparing = listening.status == ListeningStatus.preparing && !trying;
    final going = listening.isGoing && !trying;
    final pace = listening.keepsUp;
    final warning = switch (pace) {
      ListeningPace.tight => const Color(0xFFF5A623),
      ListeningPace.slow => const Color(0xFFE5533D),
      _ => null,
    };
    final action = going ? 'Pause' : 'Go on reading aloud';
    return SizedBox.square(
      dimension: 74,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (preparing)
            Positioned.fill(
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: warning ?? colors.muted,
              ),
            )
          else if (warning != null)
            Positioned.fill(
              child: DecoratedBox(
                key: const Key('listening-pace'),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: warning, width: 3),
                ),
              ),
            ),
          SizedBox.square(
            dimension: 64,
            child: Tooltip(
              // Colour alone doesn't tell everyone.
              message: warning == null ? action : '$action. ${pace!.label}',
              child: Material(
                color: colors.text,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('listening-play'),
                  onTap: onToggle,
                  child: Icon(
                    going ? Icons.pause : Icons.play_arrow,
                    size: 36,
                    color: colors.background,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A bar with round ends and a circle over its middle, drawn as one outline
/// with the corners between them rounded.
class _BarShape extends ShapeBorder {
  const _BarShape({required this.side});

  final BorderSide side;

  static const _barHeight = 56.0;
  static const _circle = 42.0;
  static const _corner = 10.0;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    // The border is drawn along the outline, and not cut off at the edge.
    final box = rect.deflate(side.width / 2);
    final middle = box.center;
    const half = _barHeight / 2;
    const end = Radius.circular(half);
    const corner = Radius.circular(_corner);
    const circle = Radius.circular(_circle - 0.5);
    // Each corner's own circle touches the bar's edge and the big circle.
    const reach = _circle - 0.5 + _corner;
    const cornerY = half + _corner;
    final cornerX = math.sqrt(reach * reach - cornerY * cornerY);
    const onCircle = (_circle - 0.5) / reach;
    final touchX = cornerX * onCircle;
    const touchY = cornerY * onCircle;
    Offset at(double x, double y) => middle + Offset(x, y);
    final left = box.left - middle.dx + half;
    final right = box.right - middle.dx - half;
    return Path()
      ..moveTo(middle.dx + left, middle.dy - half)
      ..lineTo(middle.dx - cornerX, middle.dy - half)
      ..arcToPoint(at(-touchX, -touchY), radius: corner, clockwise: false)
      ..arcToPoint(at(touchX, -touchY), radius: circle)
      ..arcToPoint(at(cornerX, -half), radius: corner, clockwise: false)
      ..lineTo(middle.dx + right, middle.dy - half)
      ..arcToPoint(at(right, half), radius: end)
      ..lineTo(middle.dx + cornerX, middle.dy + half)
      ..arcToPoint(at(touchX, touchY), radius: corner, clockwise: false)
      ..arcToPoint(at(-touchX, touchY), radius: circle)
      ..arcToPoint(at(-cornerX, half), radius: corner, clockwise: false)
      ..lineTo(middle.dx + left, middle.dy + half)
      ..arcToPoint(at(left, -half), radius: end)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(getOuterPath(rect), side.toPaint());

  @override
  ShapeBorder scale(double t) => _BarShape(side: side.scale(t));
}

/// Over the voice's bar: that the voice is still loading, or what to do while
/// a question is spoken.
class ListeningChip extends StatelessWidget {
  const ListeningChip({super.key, required this.colors, required this.text});

  final ReaderColors colors;
  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: colors.bar,
    elevation: 2,
    shape: StadiumBorder(
      side: BorderSide(color: colors.muted.withValues(alpha: 0.35)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Text(text, style: TextStyle(color: colors.muted)),
    ),
  );
}

/// What is heard of a question asked aloud: bars that follow the voice, and
/// under them the words as far as they are written down.
class DictationChip extends StatelessWidget {
  const DictationChip({
    super.key,
    required this.dictation,
    required this.colors,
  });

  final Dictation dictation;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([dictation, dictation.draft]),
    builder: (context, _) {
      final draft = dictation.draft.value;
      final records = dictation.status == DictationStatus.recording;
      if (!records && draft.isEmpty) {
        return ListeningChip(
          colors: colors,
          text: dictation.status == DictationStatus.writing
              ? 'Writing it down…'
              : 'Starting the microphone…',
        );
      }
      return Material(
        color: colors.bar,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.muted.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (records) ...[
                VoiceWaveform(
                  level: dictation.level,
                  color: colors.text,
                  width: 180,
                  height: 28,
                ),
                const SizedBox(height: 8),
              ],
              // Of a long question the end is seen.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 480,
                  maxHeight: MediaQuery.textScalerOf(context).scale(84),
                ),
                child: SingleChildScrollView(
                  reverse: true,
                  child: Text(
                    draft.isEmpty ? 'Ask your question, then tap again' : draft,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: draft.isEmpty ? colors.muted : colors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Shows [child] once it has been wanted for a moment, so that what is over
/// at once doesn't flash.
class ShownLate extends StatefulWidget {
  const ShownLate({super.key, required this.child});

  final Widget child;

  @override
  State<ShownLate> createState() => _ShownLateState();
}

class _ShownLateState extends State<ShownLate> {
  bool _shows = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      const Duration(milliseconds: 600),
      () => setState(() => _shows = true),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _shows ? widget.child : const SizedBox.shrink();
}
