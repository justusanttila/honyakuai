import 'dart:convert';

import 'package:yaml/yaml.dart';
import '../../data/models/glossary.dart' as glossary_models;
import '../../../../services/app_logger.dart';

class GlossaryYaml {
  const GlossaryYaml();

  Map<String, dynamic> toYamlMap({
    required String title,
    required String author,
    required glossary_models.BookSummary summary,
    required List<glossary_models.GlossaryEntry> entries,
    List<glossary_models.BookHistory> sourceBooks = const [],
  }) {
    return {
      'metadata': {
        'exported_at': DateTime.now().toIso8601String(),
        'source_books': sourceBooks.map((b) => b.toMap()).toList(),
      },
      'book': {'title': title, 'author': author},
      'summary': summary.toMap(),
      'glossary': entries.map((e) => e.toMap()).toList(),
    };
  }

  /// [yamlMap] as YAML. Every text is in double quotes with its own quotes
  /// and line breaks escaped, so whatever a note holds reads back the same.
  String encode(Map<String, dynamic> yamlMap) {
    final out = StringBuffer();
    _write(out, yamlMap, '');
    return out.toString();
  }

  /// Writes [map] line by line behind [indent]. The first line goes on where
  /// [out] stands when [begun], as after the dash of a list.
  static void _write(
    StringBuffer out,
    Map<String, dynamic> map,
    String indent, {
    bool begun = false,
  }) {
    for (final MapEntry(:key, :value) in map.entries) {
      if (!begun) out.write(indent);
      begun = false;
      out.write('$key:');
      switch (value) {
        case Map<String, dynamic>() when value.isNotEmpty:
          out.writeln();
          _write(out, value, '$indent  ');
        case List() when value.isNotEmpty:
          out.writeln();
          for (final item in value) {
            out.write('$indent  - ');
            if (item is Map<String, dynamic> && item.isNotEmpty) {
              _write(out, item, '$indent    ', begun: true);
            } else {
              // A JSON value is a YAML value too.
              out.writeln(jsonEncode(item));
            }
          }
        default:
          out.writeln(' ${jsonEncode(value)}');
      }
    }
  }

  /// Reads a glossary file. Throws a [FormatException] for a file that holds
  /// something else.
  GlossaryBundle parse(String yamlString) {
    final doc = _load(yamlString);
    if (doc is! Map || !doc.containsKey('glossary')) {
      throw const FormatException('The file holds no glossary');
    }
    if (doc['glossary'] is! List?) {
      throw const FormatException('The glossary in the file is not a list');
    }
    // Convert YamlMap to regular Map
    final map = _yamlToMap(doc);

    final summary = glossary_models.BookSummary.fromMap(
      _yamlToMap(map['summary']),
    );
    final entries =
        (map['glossary'] as List?)
            ?.map((e) {
              try {
                return glossary_models.GlossaryEntry.fromMap(_yamlToMap(e));
              } catch (error) {
                // Skip invalid entries (e.g., missing required fields)
                AppLogger().w(
                  'Warning: Skipping invalid glossary entry: $error',
                );
                return null;
              }
            })
            .whereType<glossary_models.GlossaryEntry>()
            .toList() ??
        <glossary_models.GlossaryEntry>[];

    final book = _yamlToMap(map['book'] ?? {});
    final title = glossary_models.yamlText(book['title']) ?? '';
    final author = glossary_models.yamlText(book['author']) ?? '';

    // Parse source books history from metadata
    final metadata = _yamlToMap(map['metadata'] ?? {});
    final sourceBooks =
        (metadata['source_books'] as List?)
            ?.map((b) => glossary_models.BookHistory.fromMap(_yamlToMap(b)))
            .toList() ??
        <glossary_models.BookHistory>[];

    return GlossaryBundle(
      title: title,
      author: author,
      summary: summary,
      entries: entries,
      sourceBooks: sourceBooks,
    );
  }

  Map<String, dynamic> _yamlToMap(dynamic yaml) {
    if (yaml is Map) {
      return Map<String, dynamic>.fromEntries(
        yaml.entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
    }
    return {};
  }

  static dynamic _load(String text) {
    try {
      return loadYaml(text);
    } on YamlException {
      final mended = [
        for (final line in const LineSplitter().convert(text))
          if (line.trim().isNotEmpty) _mend(line),
      ].join('\n');
      try {
        return loadYaml(mended);
      } on YamlException catch (e) {
        throw FormatException(
          'The file could not be read: ${e.message}'
          '${e.span == null ? '' : ' (line ${e.span!.start.line + 1})'}',
        );
      }
    }
  }

  /// Older versions exported texts without escaping what is in them, such as
  /// a note with a quotation in it or a name that starts with a dash. Such a
  /// line is quoted again.
  static String _mend(String line) {
    final match = _textLine.firstMatch(line);
    if (match == null) return line;
    final start = match.group(1)!;
    final value = match.group(2)!.trimRight();
    if (value.length > 1 && value.startsWith('"') && value.endsWith('"')) {
      return '$start${jsonEncode(value.substring(1, value.length - 1))}';
    }
    final isFine =
        _blockMark.hasMatch(value) ||
        (value.length > 1 && value.startsWith("'") && value.endsWith("'"));
    return isFine ? line : '$start${jsonEncode(value)}';
  }

  static final _textLine = RegExp(
    r'^(\s*(?:- )?(?:term|reading|pos|preferred_en|notes|gender): +'
    r'''|\s*- (?=["']))(\S.*)$''',
  );

  /// What stands before a text that goes over the lines below.
  static final _blockMark = RegExp(r'^[|>][+-]?\d*$');
}

class GlossaryBundle {
  final String title;
  final String author;
  final glossary_models.BookSummary summary;
  final List<glossary_models.GlossaryEntry> entries;
  final List<glossary_models.BookHistory> sourceBooks;

  const GlossaryBundle({
    required this.title,
    required this.author,
    required this.summary,
    required this.entries,
    this.sourceBooks = const [],
  });
}
