import 'package:dio/dio.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../../core/database/app_database.dart';
import '../../translation/domain/services/translation_engine.dart'
    show parseJsonAnswer;
import '../../ai/domain/services/ai_service.dart';

/// How some words of one series are said: names, mostly, that the voice reads
/// wrong and the user wrote out as they sound.
class Pronunciations {
  const Pronunciations(this.db, this.projectId);

  /// Those of the series [bookId] is in, or null when it is in none.
  static Future<Pronunciations?> ofBook(AppDatabase db, String bookId) async {
    final projectId = (await db.booksDao.getBook(bookId))?.projectId;
    return projectId == null ? null : Pronunciations(db, projectId);
  }

  final AppDatabase db;
  final int projectId;

  /// Each word with how it sounds, as the voice takes them.
  Future<Map<String, String>> get spellings async => {
    for (final saved in _written(await db.wordReadingsDao.ofSeries(projectId)))
      saved.word: saved.respelling!,
  };

  Stream<List<WordReadingData>> watch() =>
      db.wordReadingsDao.watchSeries(projectId).map(_written);

  /// Leaves out what an earlier build had the AI say of words, in signs that
  /// only its voice could read.
  static List<WordReadingData> _written(List<WordReadingData> saved) => [
    for (final word in saved)
      if ((word.respelling ?? '').trim().isNotEmpty) word,
  ];

  Future<WordReadingData?> of(String word) async {
    final key = WordReadings.keyOf(word);
    return _written(
      await db.wordReadingsDao.ofSeries(projectId),
    ).where((saved) => WordReadings.keyOf(saved.word) == key).firstOrNull;
  }

  Future<void> save(String word, String spelling) => db.wordReadingsDao.correct(
    projectId,
    word,
    symbols: '',
    respelling: spelling,
  );

  Future<void> remove(WordReadingData saved) =>
      db.wordReadingsDao.remove(saved.id);

  /// Asks [ai] for a few ways to write out [word], the likeliest first.
  /// [sentence] is where it was read. The glossary's original and reading of
  /// a name go along.
  Future<List<String>> suggest(
    AIService ai,
    String word, {
    String? sentence,
    CancelToken? cancelToken,
  }) async {
    final answer = parseJsonAnswer(
      await ai.generateCompletion(
        messages: [
          {
            'role': 'user',
            'content': _question(
              word,
              sentence: sentence,
              original: await _original(word),
            ),
          },
        ],
        // Room for thinking.
        maxTokens: 4000,
        temperature: 0.3,
        cancelToken: cancelToken,
      ),
    );
    final found = answer?['spellings'];
    return {
      if (found is List)
        for (final spelling in found)
          if (spelling is String && _canBeRead(spelling)) spelling.trim(),
    }.take(5).toList();
  }

  static bool _canBeRead(String spelling) =>
      spelling.length <= 80 && RegExp('[A-Za-z]').hasMatch(spelling);

  static String _question(
    String word, {
    String? sentence,
    String? original,
  }) => [
    'An English text to speech voice says "$word" wrong in a translated '
        'novel.',
    if (original != null) 'In the glossary, $original.',
    if (sentence != null) 'It was read in: $sentence',
    'Write out how the word is really said, so that the voice, which '
        'reads English spelling, gets it right. Use plain English letters '
        'in syllables with hyphens between them, such as "shee-roh-gah-nay" '
        'for Shirogane. No accents, sound symbols or capitals.',
    'The voice takes the same sound better in one spelling than in '
        'another, so give four different spellings, the likeliest first. '
        'If the word could be said in more than one way, cover those too.',
    'Return ONLY a JSON object, no markdown: '
        '{"spellings": ["<spelling>", "<spelling>"]}',
  ].join('\n');

  /// What the glossary has of [word], or of a longer name it is in.
  Future<String?> _original(String word) async {
    final key = WordReadings.keyOf(word);
    for (final entry in await db.glossaryDao.getProjectEntriesByPriority(
      projectId,
    )) {
      final name = entry.preferredEn;
      if (WordReadings.keyOf(name) != key &&
          !name
              .split(RegExp(r'[\s\-]+'))
              .any((part) => WordReadings.keyOf(part) == key)) {
        continue;
      }
      final reading = entry.reading?.trim() ?? '';
      return '"$name" is ${entry.term}${reading.isEmpty ? '' : ' ($reading)'}';
    }
    return null;
  }
}

final _around = RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true);
final _ending = RegExp("['’]s\$", caseSensitive: false);
final _honorific = RegExp(
  r'(?<=.)[-‐‑ ](?:sama|san|kun|chan|tan|dono|senpai|sensei)$',
  caseSensitive: false,
);

/// The word in what was selected that a pronunciation would be of, without
/// the marks around it and what is only hung on it: "Omui" of "Omui-sama’s".
/// Null for a longer passage, and for one an English voice can't read.
String? wordToSay(String selected) {
  final word = selected
      .trim()
      .replaceAll(_around, '')
      .replaceFirst(_ending, '')
      .replaceFirst(_honorific, '');
  return word.length > 40 ||
          word.split(RegExp(r'\s+')).length > 3 ||
          !RegExp(r'\p{Script=Latin}', unicode: true).hasMatch(word)
      ? null
      : word;
}
