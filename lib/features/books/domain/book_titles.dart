import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/book_languages.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/language/languages.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'book_details_service.dart';

/// Whether the library shows [book] under a title the reader of
/// [targetLanguage] can't read: it has no translated title, and its own is
/// in the book's language. A book read as is keeps its own on purpose.
bool titleNeedsTranslation(Book book, String targetLanguage) {
  if ((book.translatedTitle ?? '').trim().isNotEmpty || book.readAsIs) {
    return false;
  }
  final pair = languagesOf(book, targetLanguage);
  if (Languages.baseOf(pair.source.code) ==
      Languages.baseOf(pair.target.code)) {
    return false;
  }
  return !pair.scriptsDiffer ||
      book.title.runes.any(pair.source.script.hasLetter);
}

/// A book in a [translateBookTitles] request, with the terms of its
/// series' glossary that its title holds.
typedef BookToTitle = ({Book book, List<GlossaryEntry> glossary});

/// Books per request of [translateBookTitles].
const bookTitlesPerRequest = 20;

/// Translates the titles of [books], all of one language, in one request.
/// The model sees each book's author, tags and how its synopsis starts, so
/// the title fits the story. Returns the titles by book id; a book the
/// model left out, or whose title it left as it was, is missing.
Future<Map<String, String>> translateBookTitles(
  AIService ai,
  List<BookToTitle> books, {
  required LanguagePair languages,
  CancelToken? cancelToken,
}) async {
  final source = languages.source.name;
  final target = languages.target.name;
  final prompt = StringBuffer(
    'Translate the titles of these $source books into $target, for the list '
    'of a reader\'s library. The author, tags and synopsis only tell what '
    'each story is about: translate nothing but the titles. Use the title a '
    'book is known by in $target when you are sure of it. Keep names as they '
    'are romanised elsewhere, and leave out notes such as "(Web edition)".\n',
  );
  for (final (i, entry) in books.indexed) {
    final book = entry.book;
    final synopsis = (book.synopsis ?? '').trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    prompt.writeln();
    prompt.writeln('${i + 1}. ${book.title.trim()}');
    if ((book.author ?? '').trim().isNotEmpty) {
      prompt.writeln('Author: ${book.author!.trim()}');
    }
    if (book.tagList.isNotEmpty) {
      prompt.writeln('Tags: ${book.tagList.take(12).join(', ')}');
    }
    if (synopsis.isNotEmpty) {
      prompt.writeln(
        'Synopsis: ${String.fromCharCodes(synopsis.runes.take(200))}',
      );
    }
    if (entry.glossary.isNotEmpty) {
      prompt.writeln(
        'Names: ${entry.glossary.map((g) => '${g.term} → ${g.preferredEnglish}').join(', ')}',
      );
    }
  }

  Map<String, String> read(Map<String, dynamic>? answer) {
    final titles = answer?['titles'];
    return {
      if (titles is Map)
        for (final (i, entry) in books.indexed)
          entry.book.id: ?textIfTranslated(titles['${i + 1}'], languages),
    };
  }

  if (ai.supportsToolCalls) {
    try {
      return read(
        await ai.generateWithToolCall(
          messages: [
            {
              'role': 'user',
              'content':
                  '$prompt\nSubmit the titles by calling the submit_titles '
                  'tool.',
            },
          ],
          toolName: 'submit_titles',
          toolDescription: 'Submit the $target titles of the books.',
          inputSchema: {
            'type': 'object',
            'properties': {
              'titles': {
                'type': 'object',
                'description':
                    'Each book\'s $target title, by the book\'s number in '
                    'the list.',
                'additionalProperties': {'type': 'string'},
              },
            },
            'required': ['titles'],
            'additionalProperties': false,
          },
          maxTokens: _maxTokens,
          temperature: 0.3,
          cancelToken: cancelToken,
        ),
      );
    } on ToolNotCalledException catch (e) {
      final answer = parseJsonAnswer(e.text);
      if (answer != null) return read(answer);
    }
  }
  return read(
    parseJsonAnswer(
      await ai.generateCompletion(
        messages: [
          {
            'role': 'user',
            'content':
                '$prompt\nReturn ONLY a JSON object, no markdown: '
                '{"titles": {"1": "<title>", "2": "<title>"}}',
          },
        ],
        maxTokens: _maxTokens,
        temperature: 0.3,
        cancelToken: cancelToken,
      ),
    ),
  );
}

/// Room for thinking on top of twenty titles.
const _maxTokens = 8000;
