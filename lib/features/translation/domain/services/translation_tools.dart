import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/language/language_profile.dart';
import 'translation_prompts.dart';

/// Provider-neutral tool definitions for structured model output.
///
/// The translation and metadata calls force the model to call one of these
/// tools, so the provider hands back the arguments as a JSON object instead
/// of the app digging JSON out of free text. The schemas mirror the JSON
/// shapes the prompts already describe, so the same post-processing applies
/// whether the result came from a tool call or from the text fallback.
class TranslationToolSpec {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;

  const TranslationToolSpec({
    required this.name,
    required this.description,
    required this.inputSchema,
  });

  mpa.ToolDefinition get definition => mpa.ToolDefinition(
    name: name,
    description: description,
    inputSchema: inputSchema,
  );
}

const String submitTranslationToolName = 'submit_translation';
const String submitMetadataToolName = 'submit_metadata';

/// The glossary entries schema for [pair].
Map<String, dynamic> glossaryEntriesSchemaFor(LanguagePair pair) =>
    pair.isJapaneseToEnglish
        ? _glossaryEntriesSchema
        : {
            ..._glossaryEntriesSchema,
            'items': {
              ...(_glossaryEntriesSchema['items'] as Map<String, dynamic>),
              'properties': {
                'term': {
                  'type': 'string',
                  'description': pair.source.isJapanese
                      ? 'Japanese term. Character names use ・ between surname and given name.'
                      : '${pair.source.name} term, as written in the text.',
                },
                'preferred_en': {
                  'type': 'string',
                  'description':
                      'Preferred ${pair.target.name} rendering, without notes in brackets.',
                },
                'notes': {
                  'type': ['string', 'null'],
                  'description':
                      'Short usage note, including gender for characters, or null.',
                },
              },
            },
          };

const Map<String, dynamic> _glossaryEntriesSchema = {
  'type': 'array',
  'description':
      'Glossary terms that are NEW or CHANGED in this text. Empty array when '
          'there are none. Never repeat unchanged terms from the provided glossary.',
  'items': {
    'type': 'object',
    'properties': {
      'term': {
        'type': 'string',
        'description':
            'Japanese term. Character names use ・ between surname and given name.',
      },
      'preferred_en': {
        'type': 'string',
        'description':
            'Preferred English rendering, without notes in brackets.',
      },
      'notes': {
        'type': ['string', 'null'],
        'description':
            'Short usage note, including gender for characters, or null.',
      },
    },
    'required': ['term', 'preferred_en', 'notes'],
    'additionalProperties': false,
  },
};

/// Builds the `submit_translation` tool for a batch of [pageCount] pages.
///
/// A single page is returned as `content`; several pages are returned as
/// `pages` keyed `p0`, `p1`, ... so each page keeps its own boundary. Only
/// the page keys the model was actually given are required, because empty
/// and image-only pages are not sent for translation.
TranslationToolSpec buildSubmitTranslationTool({
  required bool isMultiPage,
  Iterable<String> pageKeys = const [],
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  final keys = pageKeys.toList();
  final Map<String, dynamic> body = isMultiPage
      ? {
          'pages': {
            'type': 'object',
            'description':
                'Translated Markdown for each input page, keyed exactly as in '
                    'the input (p0, p1, ...), with every ⟦n⟧ paragraph marker kept.',
            'properties': {
              for (final key in keys)
                key: {
                  'type': 'string',
                  'description': 'Translated Markdown for page $key.',
                },
            },
            'required': keys,
            'additionalProperties': false,
          },
        }
      : {
          'content': {
            'type': 'string',
            'description':
                'The translated Markdown, with every ⟦n⟧ paragraph marker kept.',
          },
        };

  return TranslationToolSpec(
    name: submitTranslationToolName,
    description: TranslationPrompts.named(
      'Submit the English translation of the Japanese Markdown, together '
      'with any new or changed glossary entries.',
      languages,
    ),
    inputSchema: {
      'type': 'object',
      'properties': {
        ...body,
        'glossary_entries': glossaryEntriesSchemaFor(languages),
      },
      'required': [isMultiPage ? 'pages' : 'content', 'glossary_entries'],
      'additionalProperties': false,
    },
  );
}

/// The `submit_metadata` tool for [pair]; [withDetails] also takes the
/// synopsis and tags.
TranslationToolSpec submitMetadataToolFor(
  LanguagePair pair, {
  bool withDetails = false,
}) => withDetails
    ? _withDetails(submitMetadataToolFor(pair), pair)
    : pair.isJapaneseToEnglish
    ? submitMetadataTool
    : TranslationToolSpec(
        name: submitMetadataToolName,
        description: TranslationPrompts.named(
          submitMetadataTool.description,
          pair,
        ),
        inputSchema: {
          ...submitMetadataTool.inputSchema,
          'properties': {
            ...(submitMetadataTool.inputSchema['properties'] as Map),
            'author': {
              'type': 'string',
              'description': 'Author name in ${pair.target.name}.',
            },
          },
        },
      );

TranslationToolSpec _withDetails(TranslationToolSpec tool, LanguagePair pair) {
  final schema = tool.inputSchema;
  return TranslationToolSpec(
    name: tool.name,
    description:
        'Submit the ${pair.target.name} translation of the book title, '
        'author name, chapter titles, synopsis and tags.',
    inputSchema: {
      ...schema,
      'properties': {
        ...(schema['properties'] as Map),
        'synopsis': {
          'type': 'string',
          'description': 'Translated synopsis, empty if there is none.',
        },
        'tags': {
          'type': 'array',
          'description':
              'Translated tags, in the same order and count as the input.',
          'items': {'type': 'string'},
        },
      },
      'required': [...(schema['required'] as List), 'synopsis', 'tags'],
    },
  );
}

/// The `submit_metadata` tool for book title, author and chapter titles.
const TranslationToolSpec submitMetadataTool = TranslationToolSpec(
  name: submitMetadataToolName,
  description:
      'Submit the English translation of the book title, author name and '
      'chapter titles.',
  inputSchema: {
    'type': 'object',
    'properties': {
      'title': {'type': 'string', 'description': 'Translated book title.'},
      'author': {
        'type': 'string',
        'description': 'Author name in English.',
      },
      'chapters': {
        'type': 'array',
        'description':
            'Translated chapter titles, in the same order and count as the input.',
        'items': {'type': 'string'},
      },
    },
    'required': ['title', 'author', 'chapters'],
    'additionalProperties': false,
  },
);
