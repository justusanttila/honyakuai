import 'package:dio/dio.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../../core/database/app_database.dart';
import '../../translation/domain/services/translation_engine.dart'
    show parseJsonAnswer;
import '../../ai/domain/services/ai_service.dart';

/// A word that the voice reads wrong, as the user wrote it out.
class Spelling {
  const Spelling(this.id, this.word, this.written, {required this.everywhere});

  final int id;
  final String word;
  final String written;

  /// Whether it is for every book, or for one series.
  final bool everywhere;
}

/// How some words are said: names, mostly, that the voice reads wrong. Each
/// is written out for one series or for every book, and what a series has of
/// its own comes first.
class Pronunciations {
  const Pronunciations(this.db, this.projectId);

  /// Those for [bookId].
  static Future<Pronunciations> ofBook(AppDatabase db, String bookId) async =>
      Pronunciations(db, (await db.booksDao.getBook(bookId))?.projectId);

  final AppDatabase db;

  /// The series, or null for a book in none: it has only those for every
  /// book.
  final int? projectId;

  /// Each word with how it sounds, as the voice takes them.
  Future<Map<String, String>> get spellings async => {
    for (final saved in [...await _everywhere(), ...await _ofSeries()])
      WordReadings.keyOf(saved.word): saved.written,
  };

  Future<List<Spelling>> _ofSeries() async => projectId == null
      ? const []
      : _inSeries(await db.wordReadingsDao.ofSeries(projectId!));

  Future<List<Spelling>> _everywhere() async =>
      _common(await db.wordReadingsDao.common());

  Stream<List<Spelling>> watchSeries() => projectId == null
      ? Stream.value(const [])
      : db.wordReadingsDao.watchSeries(projectId!).map(_inSeries);

  Stream<List<Spelling>> watchEverywhere() =>
      db.wordReadingsDao.watchCommon().map(_common);

  /// Leaves out what an earlier build had the AI say of words, in signs that
  /// only its voice could read.
  static List<Spelling> _inSeries(List<WordReadingData> saved) => [
    for (final word in saved)
      if (word.respelling case final written? when written.trim().isNotEmpty)
        Spelling(word.id, word.word, written, everywhere: false),
  ];

  static List<Spelling> _common(List<CommonReadingData> saved) => [
    for (final word in saved)
      Spelling(word.id, word.word, word.respelling, everywhere: true),
  ];

  /// The one [word] is read by, if there is one.
  Future<Spelling?> of(String word) async {
    final key = WordReadings.keyOf(word);
    return [
      ...await _ofSeries(),
      ...await _everywhere(),
    ].where((saved) => WordReadings.keyOf(saved.word) == key).firstOrNull;
  }

  /// Saves [word] for this series, or [everywhere]. The series then has none
  /// of its own, which would come first. The other way round the one for
  /// every book stays, for the other books.
  Future<void> save(String word, String written, {required bool everywhere}) =>
      db.transaction(() async {
        if (!everywhere) {
          return db.wordReadingsDao.correct(
            projectId!,
            word,
            symbols: '',
            respelling: written,
          );
        }
        await db.wordReadingsDao.correctCommon(word, written);
        final key = WordReadings.keyOf(word);
        for (final own in await _ofSeries()) {
          if (WordReadings.keyOf(own.word) == key) await remove(own);
        }
      });

  Future<void> remove(Spelling saved) => saved.everywhere
      ? db.wordReadingsDao.removeCommon(saved.id)
      : db.wordReadingsDao.remove(saved.id);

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
    if (projectId == null) return null;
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
