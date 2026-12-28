import 'dart:async';

import 'package:dio/dio.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../../core/database/app_database.dart';
import '../../ai/domain/services/ai_service.dart';

/// Asks a model something and gives back its answer.
typedef ReadingModel =
    Future<String> Function(
      String systemPrompt,
      String userPrompt, {
      required int maxTokens,
      CancelToken? cancelToken,
    });

/// The model that translates, asked in plain text.
ReadingModel readingModelFor(AIService ai) =>
    (systemPrompt, userPrompt, {required maxTokens, cancelToken}) =>
        ai.generateCompletion(
          messages: [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userPrompt},
          ],
          maxTokens: maxTokens,
          temperature: 0.2,
          cancelToken: cancelToken,
        );

/// The model answered with nothing that can be read aloud.
class UselessAnswer implements Exception {
  const UselessAnswer();

  @override
  String toString() => 'The model’s answer could not be used.';
}

/// How the names of one series are said: what is saved of them, and asking
/// the AI for the ones that aren't known yet.
///
/// [readings] follows the database, so a name corrected in the list, or come
/// from another device, is said right in the next sentence that is made.
class WordLearning {
  WordLearning._(this.db, this.projectId, this.readings);

  /// The names in [bookId]'s series, or null when it has none.
  static Future<WordLearning?> ofBook(
    AppDatabase db,
    String bookId,
    WordReadings readings,
  ) async {
    final projectId = (await db.booksDao.getBook(bookId))?.projectId;
    if (projectId == null) return null;
    final learning = WordLearning._(db, projectId, readings);
    learning._take(await db.wordReadingsDao.ofSeries(projectId));
    learning._following = db.wordReadingsDao
        .watchSeries(projectId)
        .listen(learning._take);
    return learning;
  }

  final AppDatabase db;
  final int projectId;
  final WordReadings readings;
  StreamSubscription<void>? _following;
  final _known = <String>{};
  var _saved = <String, String>{};

  /// How many words one question has. A long list makes models careless.
  static const _atOnce = 50;

  void _take(List<WordReadingData> saved) {
    _known
      ..clear()
      ..addAll([for (final one in saved) WordReadings.keyOf(one.word)]);
    readings.replaceAll(
      _saved = {for (final one in saved) one.word: one.symbols},
    );
  }

  /// Has [word] said as [symbols] until [forget], to hear it before it is
  /// saved.
  void tryOut(String word, String symbols) => readings.addAll({word: symbols});

  void forget() => readings.replaceAll(_saved);

  /// Those of [words] that nothing is saved of.
  List<UnknownWord> missing(List<UnknownWord> words) => [
    for (final word in words)
      if (!_known.contains(WordReadings.keyOf(word.text))) word,
  ];

  /// Asks [model] how [words] are said and saves it. A word without a usable
  /// answer is asked for once more, and then left to the voice's guess.
  ///
  /// One asking waits for the one before it, so that a name two chapters
  /// share is asked for once.
  Future<void> learn(
    List<UnknownWord> words,
    ReadingModel model, {
    CancelToken? cancelToken,
  }) {
    final asking = _asking.then(
      (_) => _learn(missing(words), model, cancelToken),
    );
    _asking = asking.catchError((_) {});
    return asking;
  }

  Future<void> _asking = Future.value();

  Future<void> _learn(
    List<UnknownWord> words,
    ReadingModel model,
    CancelToken? cancelToken,
  ) async {
    final hints = await _hints(words);
    for (var from = 0; from < words.length; from += _atOnce) {
      final some = words.skip(from).take(_atOnce).toList();
      final found = await _ask(some, model, hints, cancelToken);
      final again = [
        for (final word in some)
          if (!found.containsKey(word.text)) word,
      ];
      if (again.isNotEmpty) {
        found.addAll(await _ask(again, model, hints, cancelToken));
      }
      // A few words can be hopeless, but not a whole list: then it is the
      // model, and another one may do better.
      if (found.isEmpty && some.length > 4) {
        throw const UselessAnswer();
      }
      await db.wordReadingsDao.learn(projectId, {
        for (final word in some) word.text: found[word.text] ?? '',
      });
      // The voice may be waiting for them.
      _take(await db.wordReadingsDao.ofSeries(projectId));
    }
  }

  /// Asks [model] for another reading of a word that is saved already, also
  /// in place of what the user wrote. Returns whether there was one.
  Future<bool> askAgain(WordReadingData saved, ReadingModel model) async {
    final word = UnknownWord(saved.word, '');
    final hints = await _hints([word]);
    final wish = [
      ?hints[WordReadings.keyOf(saved.word)],
      if (saved.respelling case final written?)
        'the listener wrote it as "$written"'
      else if (saved.symbols.isNotEmpty)
        'the listener found this wrong: ${saved.symbols}',
    ].join('; ');
    final found = await _ask(
      [word],
      model,
      {WordReadings.keyOf(saved.word): wish},
      null,
    );
    if (found.isEmpty) return false;
    await db.transaction(() async {
      await db.wordReadingsDao.remove(saved.id);
      await db.wordReadingsDao.learn(projectId, found);
    });
    _take(await db.wordReadingsDao.ofSeries(projectId));
    return true;
  }

  /// Has [word] said the way the user wrote it.
  Future<void> correct(
    String word, {
    required String symbols,
    required String respelling,
  }) async {
    await db.wordReadingsDao.correct(
      projectId,
      word,
      symbols: symbols,
      respelling: respelling,
    );
    _take(await db.wordReadingsDao.ofSeries(projectId));
  }

  Future<void> remove(WordReadingData saved) async {
    await db.wordReadingsDao.remove(saved.id);
    _take(await db.wordReadingsDao.ofSeries(projectId));
  }

  Future<Map<String, String>> _ask(
    List<UnknownWord> words,
    ReadingModel model,
    Map<String, String> hints,
    CancelToken? cancelToken,
  ) async => readingsFrom(
    await model(
      readingInstructions,
      askForReadings(words, hints: hints),
      // About 30 tokens a word, and room to think first.
      maxTokens: 6000 + words.length * 30,
      cancelToken: cancelToken,
    ),
    words,
  );

  /// What the glossary has of [words]: a name's original, and how that is
  /// read.
  Future<Map<String, String>> _hints(List<UnknownWord> words) async {
    final wanted = {for (final word in words) WordReadings.keyOf(word.text)};
    final hints = <String, String>{};
    for (final entry in await db.glossaryDao.getProjectEntriesByPriority(
      projectId,
    )) {
      final reading = entry.reading?.trim() ?? '';
      for (final part in entry.preferredEn.split(RegExp(r'[\s\-]+'))) {
        final key = WordReadings.keyOf(part);
        if (!wanted.contains(key)) continue;
        hints.putIfAbsent(
          key,
          () =>
              '"${entry.preferredEn}" is ${entry.term}'
              '${reading.isEmpty ? '' : ' ($reading)'}',
        );
      }
    }
    return hints;
  }

  void dispose() => _following?.cancel();
}
