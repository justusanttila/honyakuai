import '../../paragraphs/domain/chapter_text.dart';
import 'review_repository.dart';
import 'selected_place.dart';

/// A paragraph the user added to the assistant's next message, by swiping
/// it in Review or from a selection in the reader.
class AddedParagraph {
  const AddedParagraph({
    required this.chapterIndex,
    required this.number,
    this.preview = '',
    this.words = '',
    this.place,
  });

  final int chapterIndex;
  final int number;

  /// The start of its English (or Japanese) text when it was added, for
  /// the chip in the composer.
  final String preview;

  /// The words of the original selected in it, when only they are meant.
  final String words;

  /// Which of them, when the original has the same words elsewhere too.
  final SelectedPlace? place;

  String get alias => ChapterText.aliasFor(chapterIndex, number);

  @override
  bool operator ==(Object other) =>
      other is AddedParagraph &&
      other.chapterIndex == chapterIndex &&
      other.number == number;

  @override
  int get hashCode => Object.hash(chapterIndex, number);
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
    final read = <int, OpenChapter?>{};
    final out = StringBuffer()
      ..writeln('$tag ${added.map((p) => p.alias).join(', ')}]');
    for (final p in added) {
      if (!read.containsKey(p.chapterIndex)) {
        read[p.chapterIndex] = await _chapter(
          repository,
          bookId,
          p.chapterIndex,
        );
      }
      final paragraph = read[p.chapterIndex]?.document.paragraph(p.number);
      out.writeln(p.alias);
      if (paragraph == null) {
        out.writeln('(This paragraph no longer exists.)');
      } else {
        out
          ..writeln('${languages.source.name}: ${_oneLine(paragraph.source)}')
          ..writeln(
            '${languages.target.name}: '
            '${_oneLine(paragraph.translation ?? '(not translated)')}',
          );
        if (p.words.isNotEmpty) {
          out.writeln('Selected in it: "${_oneLine(p.words)}"');
          if (p.place case final place?) out.writeln(place.told);
        }
      }
    }
    out.writeln(end);
    return out.toString();
  }

  /// A block that says [body] about the paragraphs [aliases], for a
  /// message about a passage put together elsewhere.
  static String wrap(Iterable<String> aliases, String body) =>
      '$tag ${aliases.join(', ')}]\n$body\n$end\n';

  static Future<OpenChapter?> _chapter(
    ReviewRepository repository,
    String bookId,
    int chapterIndex,
  ) async {
    try {
      return await repository.chapter(bookId, chapterIndex);
    } catch (_) {
      return null;
    }
  }

  static String _oneLine(String text) => text.replaceAll('\n', ' ').trim();

  static final _selectedLine = RegExp(r'^Selected in it: "(.*)"$');

  /// The words of the original that were selected in the paragraphs of the
  /// block [text] starts with, by alias.
  static Map<String, String> wordsIn(String text) {
    final (_, aliases) = strip(text);
    final words = <String, String>{};
    if (aliases.isEmpty) return words;
    String? alias;
    for (final line in text.split('\n').skip(1)) {
      if (line == end) break;
      if (aliases.contains(line)) {
        alias = line;
      } else if (_selectedLine.firstMatch(line) case final m?
          when alias != null) {
        words[alias] = m.group(1)!;
      }
    }
    return words;
  }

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
