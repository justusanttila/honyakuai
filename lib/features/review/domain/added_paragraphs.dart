import 'review_repository.dart';

/// A paragraph the user added to the assistant's next message, by swiping
/// it in Review or from a selection in the reader.
class AddedParagraph {
  const AddedParagraph({
    required this.batchIndex,
    required this.number,
    this.preview = '',
  });

  final int batchIndex;
  final int number;

  /// The start of its English (or Japanese) text when it was added, for
  /// the chip in the composer.
  final String preview;

  String get alias => 'b$batchIndex.$number';

  @override
  bool operator ==(Object other) =>
      other is AddedParagraph &&
      other.batchIndex == batchIndex &&
      other.number == number;

  @override
  int get hashCode => Object.hash(batchIndex, number);
}

/// The block of added paragraphs that goes in the user turn, and reading
/// it back when a stored chat is shown.
class AddedParagraphsBlock {
  AddedParagraphsBlock._();

  static const tag = '[Paragraphs the user added:';
  static const end = '[End of added paragraphs]';

  /// The paragraphs with their current Japanese and English, read from
  /// [repository] so edits made since they were added are included.
  static Future<String> build(
    ReviewRepository repository,
    String bookId,
    List<AddedParagraph> added,
  ) async {
    if (added.isEmpty) return '';
    final languages = await repository.languages(bookId);
    final byBatch = <int, ReviewBatch?>{};
    final out = StringBuffer()
      ..writeln('$tag ${added.map((p) => p.alias).join(', ')}]');
    for (final p in added) {
      final batch = byBatch.containsKey(p.batchIndex)
          ? byBatch[p.batchIndex]
          : byBatch[p.batchIndex] = await _batch(
              repository,
              bookId,
              p.batchIndex,
            );
      final paragraph = batch?.document.paragraphs
          .where((x) => x.number == p.number)
          .firstOrNull;
      out.writeln(p.alias);
      if (paragraph == null) {
        out.writeln('(This paragraph no longer exists.)');
      } else {
        out
          ..writeln('${languages.source.name}: ${_oneLine(paragraph.source)}')
          ..writeln(
            '${languages.target.name}: '
            '${_oneLine(paragraph.translation ?? '(missing)')}',
          );
      }
    }
    out.writeln(end);
    return out.toString();
  }

  static Future<ReviewBatch?> _batch(
    ReviewRepository repository,
    String bookId,
    int batchIndex,
  ) async {
    try {
      return await repository.batch(bookId, batchIndex);
    } catch (_) {
      return null;
    }
  }

  static String _oneLine(String text) => text.replaceAll('\n', ' ').trim();

  /// [text] without a leading block, and the aliases the block named.
  static (String, List<String>) strip(String text) {
    if (!text.startsWith(tag)) return (text, const []);
    final header = text.indexOf('\n');
    if (header < 0) return (text, const []);
    final aliases = text
        .substring(tag.length, header)
        .replaceAll(']', '')
        .split(',')
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .toList();
    final stop = text.indexOf('$end\n', header);
    if (stop < 0) return (text, const []);
    return (text.substring(stop + end.length + 1), aliases);
  }
}

/// [added] with [paragraph] added, or taken out when it is already there.
List<AddedParagraph> toggleAdded(
  List<AddedParagraph> added,
  AddedParagraph paragraph,
) => added.contains(paragraph)
    ? [
        for (final p in added)
          if (p != paragraph) p,
      ]
    : [...added, paragraph];

/// A short preview of a paragraph for its chip.
String previewOf(String? english, String japanese) {
  final text = (english == null || english.trim().isEmpty ? japanese : english)
      .replaceAll('\n', ' ')
      .trim();
  return text.length <= 40 ? text : '${text.substring(0, 39).trimRight()}…';
}
