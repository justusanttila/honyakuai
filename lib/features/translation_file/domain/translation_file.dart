import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The file is not a translation file, is damaged, or comes from a newer
/// app. The text is for the reader.
class TranslationFileException implements Exception {
  const TranslationFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One line of the original in a translation file, with its translation.
class FileLine {
  const FileLine({
    required this.at,
    required this.source,
    this.translation = '',
    this.gap = false,
    this.joined = false,
    this.notes = const [],
    this.summary,
    this.summaryOutdated = false,
  });

  /// Its place in the chapter, from 0.
  final int at;
  final String source;
  final String translation;

  /// A break between scenes comes before it.
  final bool gap;

  /// It goes on with the paragraph above, which holds the translation.
  final bool joined;

  /// Review notes, with the fields of `TranslationIssue`.
  final List<Map<String, dynamic>> notes;

  /// What happens here, as the chapter's summary says it.
  final String? summary;
  final bool summaryOutdated;

  Map<String, dynamic> toJson() => {
    'at': at,
    's': source,
    if (translation.isNotEmpty) 't': translation,
    if (gap) 'gap': true,
    if (joined) 'joined': true,
    if (notes.isNotEmpty) 'notes': notes,
    'summary': ?summary,
    if (summaryOutdated) 'summary_outdated': true,
  };

  static FileLine fromJson(Map<String, dynamic> json) => FileLine(
    at: json['at'] as int,
    source: json['s'] as String,
    translation: json['t'] as String? ?? '',
    gap: json['gap'] == true,
    joined: json['joined'] == true,
    notes: [
      for (final note in json['notes'] as List? ?? const [])
        Map<String, dynamic>.from(note as Map),
    ],
    summary: json['summary'] as String?,
    summaryOutdated: json['summary_outdated'] == true,
  );
}

/// One chapter in a translation file.
class FileChapter {
  const FileChapter({
    required this.index,
    required this.title,
    required this.lines,
    this.translatedTitle = '',
    this.titleByHand = false,
    this.suggestedTitle,
    this.htmlPrefix = '',
    this.htmlSuffix = '',
    this.sourceHref = '',
    this.originalFilename,
    this.imageRefs = '[]',
    this.sourceUrl,
    this.siteNumber,
    this.lineCount,
  });

  /// Its place in the book, from 0.
  final int index;
  final String title;
  final String translatedTitle;

  /// Whether whoever made the file chose that title.
  final bool titleByHand;
  final String? suggestedTitle;
  final String htmlPrefix;
  final String htmlSuffix;
  final String sourceHref;
  final String? originalFilename;

  /// A JSON list, as the chapters table keeps it.
  final String imageRefs;
  final String? sourceUrl;

  /// Its number on its site, when its place and page don't say it.
  final int? siteNumber;

  /// How many lines the original has; more than [lines] when the file was
  /// made without some.
  final int? lineCount;
  final List<FileLine> lines;

  /// Whether every line of the original is in the file.
  bool get isComplete =>
      lineCount == lines.length &&
      (lines.isEmpty || lines.last.at == lines.length - 1);

  Map<String, dynamic> toJson() => {
    'index': index,
    'title': title,
    if (translatedTitle.isNotEmpty) 'translated_title': translatedTitle,
    if (titleByHand) 'title_by_hand': true,
    'suggested_title': ?suggestedTitle,
    'html_prefix': htmlPrefix,
    'html_suffix': htmlSuffix,
    'source_href': sourceHref,
    'original_filename': ?originalFilename,
    'image_refs': imageRefs,
    'source_url': ?sourceUrl,
    'site_number': ?siteNumber,
    'line_count': ?lineCount,
    'lines': [for (final line in lines) line.toJson()],
  };

  static FileChapter fromJson(Map<String, dynamic> json) => FileChapter(
    index: json['index'] as int,
    title: json['title'] as String,
    translatedTitle: json['translated_title'] as String? ?? '',
    titleByHand: json['title_by_hand'] == true,
    suggestedTitle: json['suggested_title'] as String?,
    htmlPrefix: json['html_prefix'] as String? ?? '',
    htmlSuffix: json['html_suffix'] as String? ?? '',
    sourceHref: json['source_href'] as String? ?? '',
    originalFilename: json['original_filename'] as String?,
    imageRefs: json['image_refs'] as String? ?? '[]',
    sourceUrl: json['source_url'] as String?,
    siteNumber: json['site_number'] as int?,
    lineCount: json['line_count'] as int?,
    lines: [
      for (final line in json['lines'] as List)
        FileLine.fromJson(Map<String, dynamic>.from(line as Map)),
    ]..sort((a, b) => a.at.compareTo(b.at)),
  );
}

/// A term of the series' glossary in a translation file.
class FileTerm {
  const FileTerm({
    required this.term,
    required this.translation,
    this.notes,
    this.reading,
    this.gender,
    this.priority = 0,
    this.aliases = const [],
  });

  final String term;
  final String translation;
  final String? notes;
  final String? reading;
  final String? gender;
  final int priority;
  final List<String> aliases;

  Map<String, dynamic> toJson() => {
    'term': term,
    'translation': translation,
    'notes': ?notes,
    'reading': ?reading,
    'gender': ?gender,
    if (priority != 0) 'priority': priority,
    if (aliases.isNotEmpty) 'aliases': aliases,
  };

  static FileTerm fromJson(Map<String, dynamic> json) => FileTerm(
    term: json['term'] as String,
    translation: json['translation'] as String,
    notes: json['notes'] as String?,
    reading: json['reading'] as String?,
    gender: json['gender'] as String?,
    priority: json['priority'] as int? ?? 0,
    aliases: [
      for (final a in json['aliases'] as List? ?? const []) a as String,
    ],
  );
}

/// A picture of the book in a translation file.
class FilePicture {
  const FilePicture({
    required this.path,
    required this.mediaType,
    required this.bytes,
  });

  /// How the chapters refer to it: a path in the EPUB, or a web address.
  final String path;
  final String mediaType;
  final Uint8List bytes;
}

/// One book's translation with everything it needs: the original text, its
/// titles, notes, glossary and pictures. Saved as a `.honyaku` file, a zip
/// of `book.json` and the pictures.
///
/// [version] goes up when an older build could not read a file any more;
/// a field it can do without is simply added. Every version stays readable.
class TranslationFile {
  const TranslationFile({
    required this.bookId,
    required this.book,
    required this.targetLanguage,
    required this.chapters,
    this.seriesName,
    this.honorifics,
    this.glossary = const [],
    this.pictures = const [],
  });

  static const extension = 'honyaku';
  static const format = 'honyaku-translation';
  static const version = 1;

  static bool isPath(String path) => path.toLowerCase().endsWith('.$extension');

  /// The book's id, the same on every device that has it.
  final String bookId;

  /// The book's titles, author, synopsis and the like, by the names of the
  /// books table's columns. Nothing about the reader is among them.
  final Map<String, dynamic> book;

  /// The language it is translated into.
  final String targetLanguage;
  final String? seriesName;
  final String? honorifics;
  final List<FileTerm> glossary;
  final List<FileChapter> chapters;
  final List<FilePicture> pictures;

  String get title {
    final translated = (book['translated_title'] as String? ?? '').trim();
    return translated.isEmpty ? book['title'] as String : translated;
  }

  Map<String, dynamic> _json() => {
    'format': format,
    'version': version,
    'id': bookId,
    'target_language': targetLanguage,
    'book': book,
    'series': {'name': ?seriesName, 'honorifics': ?honorifics},
    'glossary': [for (final term in glossary) term.toJson()],
    'chapters': [for (final chapter in chapters) chapter.toJson()],
    'pictures': [
      for (final (i, picture) in pictures.indexed)
        {'path': picture.path, 'type': picture.mediaType, 'file': _nameOf(i)},
    ],
  };

  static String _nameOf(int i) => 'pictures/$i';

  Uint8List encode() {
    final archive = Archive();
    final json = utf8.encode(jsonEncode(_json()));
    archive.addFile(ArchiveFile('book.json', json.length, json));
    for (final (i, picture) in pictures.indexed) {
      // Pictures are compressed already.
      archive.addFile(
        ArchiveFile.noCompress(_nameOf(i), picture.bytes.length, picture.bytes),
      );
    }
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static TranslationFile decode(List<int> bytes) {
    const broken = TranslationFileException(
      'This translation file can\'t be read. It may be damaged or cut short.',
    );
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final entry = archive.findFile('book.json');
      if (entry == null) throw broken;
      final json = jsonDecode(utf8.decode(entry.content as List<int>));
      if (json is! Map<String, dynamic> || json['format'] != format) {
        throw const TranslationFileException(
          'This is not a HonyakuAI translation file.',
        );
      }
      if ((json['version'] as int) > version) {
        throw const TranslationFileException(
          'This translation file was made by a newer HonyakuAI. Update the '
          'app to import it.',
        );
      }
      final series = json['series'] as Map? ?? const {};
      return TranslationFile(
        bookId: json['id'] as String,
        book: Map<String, dynamic>.from(json['book'] as Map)
          ..putIfAbsent('title', () => throw broken),
        targetLanguage: json['target_language'] as String? ?? 'en',
        seriesName: series['name'] as String?,
        honorifics: series['honorifics'] as String?,
        glossary: [
          for (final term in json['glossary'] as List? ?? const [])
            FileTerm.fromJson(Map<String, dynamic>.from(term as Map)),
        ],
        chapters: [
          for (final chapter in json['chapters'] as List)
            FileChapter.fromJson(Map<String, dynamic>.from(chapter as Map)),
        ]..sort((a, b) => a.index.compareTo(b.index)),
        pictures: [
          for (final picture in json['pictures'] as List? ?? const [])
            if (archive.findFile('${(picture as Map)['file']}')
                case final file?)
              FilePicture(
                path: picture['path'] as String,
                mediaType: picture['type'] as String,
                bytes: Uint8List.fromList(file.content as List<int>),
              ),
        ],
      );
    } on TranslationFileException {
      rethrow;
    } catch (_) {
      // A wrong type or a missing field is as unreadable as a broken zip.
      throw broken;
    }
  }

  /// Reads the file at [path], away from the screen's thread.
  static Future<TranslationFile> read(String path) =>
      Isolate.run(() => decode(File(path).readAsBytesSync()));

  Future<void> write(String path) => _write(this, path);

  // Static, so the isolate is sent nothing but these.
  static Future<void> _write(TranslationFile file, String path) =>
      Isolate.run(() => File(path).writeAsBytesSync(file.encode()));
}
