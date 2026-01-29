import 'package:json2yaml/json2yaml.dart';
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
      'book': {
        'title': title,
        'author': author,
      },
      'summary': summary.toMap(),
      'glossary': entries.map((e) => e.toMap()).toList(),
    };
  }

  String encode(Map<String, dynamic> yamlMap) {
    return json2yaml(yamlMap, yamlStyle: YamlStyle.generic);
  }

  GlossaryBundle parse(String yamlString) {
    // Preprocess YAML to handle null/empty lines that can cause parsing failures
    final cleanedYaml = _preprocessYaml(yamlString);
    final doc = loadYaml(cleanedYaml);
    // Convert YamlMap to regular Map
    final map = _yamlToMap(doc);

    final summary =
        glossary_models.BookSummary.fromMap(_yamlToMap(map['summary']));
    final entries = (map['glossary'] as List?)
            ?.map((e) {
              try {
                return glossary_models.GlossaryEntry.fromMap(_yamlToMap(e));
              } catch (error) {
                // Skip invalid entries (e.g., missing required fields)
                AppLogger()
                    .w('Warning: Skipping invalid glossary entry: $error');
                return null;
              }
            })
            .whereType<glossary_models.GlossaryEntry>()
            .toList() ??
        <glossary_models.GlossaryEntry>[];

    final book = _yamlToMap(map['book'] ?? {});
    final title = book['title'] as String? ?? '';
    final author = book['author'] as String? ?? '';

    // Parse source books history from metadata
    final metadata = _yamlToMap(map['metadata'] ?? {});
    final sourceBooks = (metadata['source_books'] as List?)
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

  String _preprocessYaml(String yamlString) {
    final lines = yamlString.split('\n');
    final processedLines = <String>[];

    for (final line in lines) {
      // Skip completely empty lines or lines with only whitespace
      if (line.trim().isEmpty) {
        continue;
      }
      processedLines.add(line);
    }

    // Ensure the YAML ends with a newline if it had one originally
    final result = processedLines.join('\n');
    return yamlString.endsWith('\n') ? '$result\n' : result;
  }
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
