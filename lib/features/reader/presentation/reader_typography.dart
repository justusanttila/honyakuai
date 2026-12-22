import 'package:material_ui/material_ui.dart';

import '../domain/reader_document.dart';
import 'reader_settings.dart';

/// The text styles and spacing the reader lays out and paints with. The
/// paginator and the page painter must use the same values, or text that
/// was measured to fit would overflow.
@immutable
class ReaderTypography {
  ReaderTypography(this.settings, this.colors, this.textScaler);

  final ReaderSettings settings;
  final ReaderColors colors;
  final TextScaler textScaler;

  String? get _family =>
      settings.font == ReaderFont.merriweather ? merriweather : null;

  late final TextStyle body = TextStyle(
    inherit: false,
    fontFamily: _family,
    fontSize: settings.fontSize,
    height: settings.lineHeight,
    color: colors.text,
    textBaseline: TextBaseline.alphabetic,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Space above a paragraph that follows another on the same page.
  double get paragraphGap => settings.fontSize * 0.55;

  TextStyle styleFor(ReaderTextBlock block) => block.untranslated
      ? _styleOf(block).copyWith(color: colors.muted)
      : _styleOf(block);

  TextStyle _styleOf(ReaderTextBlock block) => switch (block.kind) {
    TextBlockKind.chapterTitle => body.copyWith(
      fontSize: settings.fontSize * 1.45,
      fontWeight: FontWeight.w700,
      height: 1.3,
    ),
    TextBlockKind.heading => body.copyWith(
      fontSize: settings.fontSize * (block.headingLevel <= 1 ? 1.3 : 1.12),
      fontWeight: FontWeight.w700,
      height: 1.35,
    ),
    TextBlockKind.notice => body.copyWith(
      fontStyle: FontStyle.italic,
      color: colors.muted,
      fontSize: settings.fontSize * 0.9,
    ),
    TextBlockKind.centered || TextBlockKind.paragraph => body,
  };

  TextAlign alignFor(ReaderTextBlock block) => switch (block.kind) {
    TextBlockKind.chapterTitle ||
    TextBlockKind.centered ||
    TextBlockKind.notice => TextAlign.center,
    TextBlockKind.heading => TextAlign.start,
    TextBlockKind.paragraph =>
      settings.justify ? TextAlign.justify : TextAlign.start,
  };

  /// Space above [block] when something comes before it on the page.
  double gapBefore(ReaderBlock block) => switch (block) {
    ReaderTextBlock(kind: TextBlockKind.heading) => settings.fontSize * 1.2,
    ReaderTextBlock(kind: TextBlockKind.centered) => settings.fontSize * 0.9,
    ReaderImageBlock() => settings.fontSize * 0.8,
    _ => paragraphGap,
  };

  /// Space above what follows a break between scenes: a line and a half
  /// more than between paragraphs, so the break reads as a pause without
  /// a mark of its own.
  double get sceneGap =>
      settings.fontSize * settings.lineHeight * 1.5 + paragraphGap;

  /// Space below a chapter title.
  double get afterTitle => settings.fontSize * 1.6;

  TextSpan span(ReaderTextBlock block, StyledText text) {
    final base = styleFor(block);
    return TextSpan(
      style: base,
      children: [
        for (final run in text.runs)
          TextSpan(
            text: run.text,
            style: base.copyWith(
              fontWeight: run.bold || run.emphasis ? FontWeight.w700 : null,
              fontStyle: run.italic ? FontStyle.italic : null,
              fontSize: run.superscript ? base.fontSize! * 0.7 : null,
            ),
          ),
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderTypography &&
      other.settings == settings &&
      other.colors == colors &&
      other.textScaler == textScaler;

  @override
  int get hashCode => Object.hash(settings, colors, textScaler);
}
