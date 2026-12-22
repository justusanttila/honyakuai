import '../../../core/text/furigana.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import '../../translation/domain/services/translation_engine.dart';

/// One line of the original as stored: a paragraph row.
class SourceRow {
  const SourceRow({
    required this.id,
    required this.position,
    required this.source,
    this.gapBefore = false,
  });

  final int id;

  /// The line's place in its chapter, from 0.
  final int position;

  /// Markdown with readings (`{野中|のなか}`).
  final String source;
  final bool gapBefore;
}

/// One paragraph of a chapter with its translation: a line of the
/// original, or several joined because they are one sentence.
class ChapterParagraph {
  ChapterParagraph({
    required this.chapterIndex,
    required this.rows,
    this.translation,
  }) : assert(rows.isNotEmpty);

  final int chapterIndex;

  /// The lines of the original, in order. The first one's row holds the
  /// translation of them all.
  final List<SourceRow> rows;

  /// The translation; null while there is none. A line break in it starts
  /// another paragraph on the page.
  final String? translation;

  /// The row the translation is stored in.
  int get id => rows.first.id;

  /// The paragraph's number in the chapter, from 1: its line's place in the
  /// original, so it stays the same when paragraphs around it are joined.
  int get number => rows.first.position + 1;

  /// The number of its last line, the same as [number] unless joined.
  int get lastNumber => rows.last.position + 1;

  /// How people and tools name it: `c12.3`.
  String get alias => ChapterText.aliasFor(chapterIndex, number);

  /// The original with its readings.
  late final String annotatedSource = rows
      .map((r) => r.source)
      .reduce(ParagraphJoins.joinSource);

  /// The original as plain text, to search and check in.
  late final String source = Furigana.strip(annotatedSource);

  bool get isTranslated => translation != null;
  bool get isJoined => rows.length > 1;

  /// Whether the author left a break between scenes before it.
  bool get gapBefore => rows.first.gapBefore;

  /// Whether it holds nothing but pictures, so there is nothing to
  /// translate.
  bool get isPicture => isPictureLine(annotatedSource);

  static final _pictures = RegExp(r'^\s*(?:\{\{IMG:\d+\}\}\s*)+$');

  static bool isPictureLine(String source) =>
      source.contains('{{IMG:') && _pictures.hasMatch(source);

  ChapterParagraph withTranslation(String? text) => ChapterParagraph(
    chapterIndex: chapterIndex,
    rows: rows,
    translation: text,
  );
}

/// A chapter as paragraphs with their translations.
class ChapterText {
  ChapterText({
    required this.chapterId,
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    this.suggestedTitle,
    required List<ChapterParagraph> paragraphs,
  }) : paragraphs = List.unmodifiable(paragraphs);

  final int chapterId;
  final int chapterIndex;
  final String title;
  final String translatedTitle;

  /// A better title the model has for it, not used until the user says so.
  final String? suggestedTitle;
  final List<ChapterParagraph> paragraphs;

  /// The title to show: translated where there is one.
  String get shownTitle =>
      translatedTitle.trim().isEmpty ? title.trim() : translatedTitle.trim();

  /// The chapter's number as people count: from 1.
  int get number => chapterIndex + 1;

  bool get hasTranslation => anyTranslated(paragraphs);
  bool get isTranslated => paragraphs.every((p) => p.isTranslated);

  /// Whether there is a translation to read in [paragraphs]. A picture
  /// counts only in a chapter that is nothing but pictures.
  static bool anyTranslated(List<ChapterParagraph> paragraphs) {
    final onlyPictures = paragraphs.every((p) => p.isPicture);
    return paragraphs.any(
      (p) => p.isTranslated && (onlyPictures || !p.isPicture),
    );
  }

  static String aliasFor(int chapterIndex, int number) =>
      'c${chapterIndex + 1}.$number';

  static final _alias = RegExp(
    r'^\[?c(-?\d+)\.(\d+)\]?$',
    caseSensitive: false,
  );

  /// Parses `c12.3` into the chapter's index (11) and the paragraph's
  /// number (3).
  static ({int chapterIndex, int number})? parseAlias(String alias) {
    final match = _alias.firstMatch(alias.trim());
    if (match == null) return null;
    return (
      chapterIndex: int.parse(match.group(1)!) - 1,
      number: int.parse(match.group(2)!),
    );
  }

  /// The paragraph with [number]; for a line joined to the paragraph above
  /// it, that paragraph.
  ChapterParagraph? paragraph(int number) {
    final at = indexOf(number);
    return at < 0 ? null : paragraphs[at];
  }

  /// Where the paragraph with [number] is in [paragraphs], or -1.
  int indexOf(int number) => paragraphs.indexWhere(
    (p) => p.number <= number && number <= p.lastNumber,
  );

  /// The paragraph stored in row [id], or joined into one that is.
  ChapterParagraph? byRow(int id) =>
      paragraphs.where((p) => p.rows.any((row) => row.id == id)).firstOrNull;

  /// The paragraphs from number [from] to number [to].
  List<ChapterParagraph> range(int from, int to) => [
    for (final p in paragraphs)
      if (p.lastNumber >= from && p.number <= to) p,
  ];

  ChapterText withParagraphs(List<ChapterParagraph> paragraphs) => ChapterText(
    suggestedTitle: suggestedTitle,
    chapterId: chapterId,
    chapterIndex: chapterIndex,
    title: title,
    translatedTitle: translatedTitle,
    paragraphs: paragraphs,
  );

  /// The translation as exports show it, as XHTML. A paragraph with none
  /// shows its original, in the class `untranslated`, which is gray.
  ///
  /// With [originalLanguage] every translated paragraph is followed by its
  /// original in that language, in the class `original`, with the readings
  /// over its words.
  String renderTranslation({String? originalLanguage}) {
    String originalPage(ChapterParagraph p) => originalLanguage == null
        ? TranslationEngine.renderPage(p.source)
        : Furigana.toRuby(TranslationEngine.renderPage(p.annotatedSource));
    final out = <String>[];
    for (final p in paragraphs) {
      final page = p.isTranslated
          ? TranslationEngine.renderPage(p.translation!)
          : originalPage(p);
      if (page.isEmpty) continue;
      if (p.gapBefore && out.isNotEmpty) out.add('<br/>\n<br/>');
      out.add(
        p.isTranslated || p.isPicture
            ? page
            : page.replaceAllMapped(
                _blockStart,
                (m) => '<${m.group(1)} class="untranslated">',
              ),
      );
      if (originalLanguage == null || !p.isTranslated || p.isPicture) continue;
      out.add(
        originalPage(p).replaceAllMapped(
          // A heading's original is not a heading of the book.
          _blockTag,
          (m) => m.group(1) == null
              ? '<p class="original" lang="$originalLanguage" '
                    'xml:lang="$originalLanguage">'
              : '</p>',
        ),
      );
    }
    return out.join('\n');
  }

  static final _blockTag = RegExp(
    r'^<(?:p|h[1-6])>|<(/)(?:p|h[1-6])>',
    multiLine: true,
  );

  static final _blockStart = RegExp(r'^<(p|h[1-6])>', multiLine: true);

  /// The translation as Markdown, a blank line between paragraphs and a
  /// line of asterisks where a scene ends. A paragraph with none is in the
  /// original, and pictures are left out.
  String renderMarkdown() {
    final out = <String>[];
    for (final p in paragraphs) {
      final text = (p.translation ?? p.source)
          .replaceAll(_picture, '')
          .split('\n')
          .map((line) => line.trimRight())
          .where((line) => line.isNotEmpty)
          .join('\n\n');
      if (text.isEmpty) continue;
      if (p.gapBefore && out.isNotEmpty) out.add('* * *');
      out.add(text);
    }
    return out.join('\n\n');
  }

  static final _picture = RegExp(r'\{\{IMG:\d+\}\}');

  /// The chapter as a model reads it: one block of name, original and
  /// translation per paragraph. [from] and [to] limit it to some numbers.
  String render({int? from, int? to, bool includeSource = true}) {
    final buffer = StringBuffer();
    for (final p in paragraphs) {
      if (from != null && p.lastNumber < from) continue;
      if (to != null && p.number > to) break;
      buffer.writeln(p.alias);
      if (includeSource) buffer.writeln('  JA: ${p.annotatedSource}');
      buffer.writeln(
        '  EN: ${p.translation?.replaceAll('\n', '\n      ') ?? '(not translated)'}',
      );
    }
    return buffer.toString().trimRight();
  }
}
