import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/language/language_profile.dart';
import '../../../summaries/domain/summary_text.dart';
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
Map<String, dynamic> glossaryEntriesSchemaFor(LanguagePair pair) => {
  'type': 'array',
  'description':
      'Glossary terms that are NEW or CHANGED in this text. Empty array when '
      'there are none. Never repeat unchanged terms from the provided glossary.',
  'items': {
    'type': 'object',
    'properties': {
      'term': {
        'type': 'string',
        'description': pair.source.isJapanese
            ? 'Japanese term, without readings. Character names use ・ '
                  'between surname and given name.'
            : '${pair.source.name} term, as written in the text.',
      },
      'preferred_en': {
        'type': 'string',
        'description':
            'Preferred ${pair.target.name} rendering, without notes in brackets '
            'or brackets around it.',
      },
      'reading': {
        'type': ['string', 'null'],
        'description': pair.source.isJapanese
            ? 'How the term is read, in kana, when the text shows it or it is '
                  'certain; otherwise null.'
            : 'How the term is pronounced, when that is certain and useful; '
                  'otherwise null.',
      },
      'gender': {
        'type': ['string', 'null'],
        'description':
            '"male" or "female" for a character whose gender the text makes '
            'clear; otherwise null.',
      },
      'notes': {
        'type': ['string', 'null'],
        'description': 'Short usage note, or null.',
      },
    },
    'required': ['term', 'preferred_en', 'reading', 'gender', 'notes'],
    'additionalProperties': false,
  },
};

/// The `submit_translation` tool for [languages]. Its schema never changes
/// between requests: tools sit at the start of the prompt, so a schema that
/// named each request's pages would throw the whole prompt cache away every
/// time.
TranslationToolSpec submitTranslationToolFor(LanguagePair languages) =>
    TranslationToolSpec(
      name: submitTranslationToolName,
      description: TranslationPrompts.named(
        'Submit the English translation of the text you were given: every '
        'page, keyed exactly as in the input (p0, p1, ...), together with '
        'glossary entries that are new or changed.',
        languages,
      ),
      inputSchema: {
        'type': 'object',
        'properties': {
          'pages': {
            'type': 'object',
            'description':
                'Translated Markdown for each input page, with every ⟦n⟧ '
                'paragraph marker kept.',
            'additionalProperties': {'type': 'string'},
          },
          'summaries': SummaryText.schema(
            'What happens in this text, for the chapters the message names '
            'under "Summary lines wanted" and with that many lines for each. '
            '${SummaryText.instructions(languages)} '
            'Leave it out when the message asks for none.',
          ),
          'glossary_entries': glossaryEntriesSchemaFor(languages),
          'titles': {
            'type': 'object',
            'description':
                'Only when the message names chapter titles that are not '
                "translated yet: their translations, by the chapter's number. "
                'Leave it out otherwise.',
            'additionalProperties': {'type': 'string'},
          },
          'better_titles': {
            'type': 'object',
            'description':
                'Only when the message names chapters that end in this text: '
                'a better title for one whose title misses the point, by the '
                "chapter's number. Leave it out otherwise.",
            'additionalProperties': {'type': 'string'},
          },
        },
        'required': ['pages', 'glossary_entries'],
        'additionalProperties': false,
      },
    );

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
      'author': {'type': 'string', 'description': 'Author name in English.'},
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
