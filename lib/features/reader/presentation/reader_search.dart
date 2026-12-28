part of 'reader_view.dart';

/// The words of a search on one piece of a page: where each match lies in
/// the piece, and which one the reader is at.
typedef _PieceMatches = ({List<(int, int)> ranges, int? current});

/// Names a text of the book for the search: its chapter and its block there.
typedef _SearchId = (String, int);

/// Marks the matches of a search, selected words the page keeps and the words
/// being read aloud, behind the letters [child] draws.
///
/// The boxes are painted from the text once it is laid out, rather than set
/// as a background of its spans: cutting the spans up could break the lines
/// elsewhere than where the paginator measured them.
class _MatchMarks extends SingleChildRenderObjectWidget {
  const _MatchMarks({
    super.key,
    required this.matches,
    required this.held,
    required this.spoken,
    required this.spokenWaits,
    required this.colors,
    required super.child,
  });

  final _PieceMatches? matches;

  /// The part of the text marked as selected.
  final (int, int)? held;

  /// The part of the text the voice is at.
  final (int, int)? spoken;

  /// Whether the voice waits there instead of speaking.
  final bool spokenWaits;
  final ReaderColors colors;

  @override
  _RenderMatchMarks createRenderObject(BuildContext context) =>
      _RenderMatchMarks(matches, held, spoken, spokenWaits, colors);

  @override
  void updateRenderObject(BuildContext context, _RenderMatchMarks render) =>
      render.update(matches, held, spoken, spokenWaits, colors);
}

class _RenderMatchMarks extends RenderProxyBox {
  _RenderMatchMarks(
    this._matches,
    this._held,
    this._spoken,
    this._spokenWaits,
    this._colors,
  );

  _PieceMatches? _matches;
  (int, int)? _held;
  (int, int)? _spoken;
  bool _spokenWaits;
  ReaderColors _colors;

  void update(
    _PieceMatches? matches,
    (int, int)? held,
    (int, int)? spoken,
    bool spokenWaits,
    ReaderColors colors,
  ) {
    if (matches != null || _matches != null) markNeedsPaint();
    if (held != null || _held != null) markNeedsPaint();
    if (spoken != null || _spoken != null) markNeedsPaint();
    _matches = matches;
    _held = held;
    _spoken = spoken;
    _spokenWaits = spokenWaits;
    _colors = colors;
  }

  RenderParagraph? get _paragraph {
    RenderParagraph? found;
    void visit(RenderObject node) {
      if (found != null) return;
      if (node is RenderParagraph) {
        found = node;
      } else {
        node.visitChildren(visit);
      }
    }

    visitChildren(visit);
    return found;
  }

  /// A box per line that [range] runs over, in this box's coordinates.
  List<Rect> _boxes(RenderParagraph paragraph, (int, int) range) {
    final transform = paragraph.getTransformTo(this);
    return [
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: range.$1, extentOffset: range.$2),
      ))
        MatrixUtils.transformRect(transform, box.toRect()),
    ];
  }

  /// Where [range] lies, or null when there is nothing in it.
  Rect? rectOf((int, int) range) {
    final paragraph = _paragraph;
    if (paragraph == null) return null;
    final boxes = _boxes(paragraph, range);
    return boxes.isEmpty ? null : boxes.reduce((a, b) => a.expandToInclude(b));
  }

  /// Where the match the reader is at lies, or null when it isn't here.
  Rect? get currentRect {
    final matches = _matches;
    final current = matches?.current;
    if (matches == null || current == null) return null;
    return rectOf(matches.ranges[current]);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final matches = _matches;
    final paragraph = _paragraph;
    final spoken = _spoken;
    if (spoken != null && paragraph != null) {
      final paint = Paint()..color = _colors.spoken;
      final line = Paint()..color = _colors.spoken.withValues(alpha: 1);
      for (final box in _boxes(paragraph, spoken)) {
        final here = box.shift(offset);
        // Underlined while it waits there, filled while it speaks.
        _spokenWaits
            ? context.canvas.drawRect(
                Rect.fromLTRB(
                  here.left,
                  here.bottom - 2,
                  here.right,
                  here.bottom,
                ),
                line,
              )
            : context.canvas.drawRect(here, paint);
      }
    }
    if (matches != null && paragraph != null) {
      for (final (index, range) in matches.ranges.indexed) {
        final paint = Paint()
          ..color = index == matches.current
              ? _colors.currentMatch
              : _colors.match;
        for (final box in _boxes(paragraph, range)) {
          context.canvas.drawRRect(
            RRect.fromRectAndRadius(
              box.shift(offset).inflate(1),
              const Radius.circular(3),
            ),
            paint,
          );
        }
      }
    }
    final held = _held;
    if (held != null && paragraph != null) {
      final paint = Paint()..color = _colors.selection;
      for (final box in _boxes(paragraph, held)) {
        context.canvas.drawRect(box.shift(offset), paint);
      }
    }
    super.paint(context, offset);
  }
}

/// The search field in the page's colours, whatever theme the app has.
class _ReaderSearchBar extends StatelessWidget {
  const _ReaderSearchBar({
    required this.controller,
    required this.focusNode,
    required this.colors,
  });

  final TextSearchController controller;
  final FocusNode focusNode;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          brightness: colors.brightness,
          primary: colors.text,
          surfaceContainerHigh: colors.bar,
          onSurface: colors.text,
          onSurfaceVariant: colors.muted,
        ),
        textSelectionTheme: theme.textSelectionTheme.copyWith(
          cursorColor: colors.text,
          selectionHandleColor: colors.muted,
        ),
        textTheme: theme.textTheme.apply(
          bodyColor: colors.text,
          displayColor: colors.text,
        ),
      ),
      child: TextSearchBar(
        controller: controller,
        focusNode: focusNode,
        hintText: 'Find in the book',
      ),
    );
  }
}
