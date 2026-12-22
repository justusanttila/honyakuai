import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/language/book_languages.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';
import '../../glossary/data/repositories/glossary_repository.dart';
import '../../translation/domain/services/translation_engine.dart';
import '../domain/book_titles.dart';

/// How far the library's titles are: [done] of [total] books asked for
/// since it was last idle, and why some have none.
class BookTitlesState {
  const BookTitlesState({
    this.busy = false,
    this.done = 0,
    this.total = 0,
    this.error,
  });

  final bool busy;
  final int done;
  final int total;
  final String? error;
}

/// Translates book titles across the library, [bookTitlesPerRequest] books
/// a request. Only books without a translated title are done, and one that
/// gets a title meanwhile, by hand or from a run, keeps it.
final bookTitlesProvider = StateNotifierProvider<BookTitles, BookTitlesState>(
  BookTitles.new,
);

/// Whether each newly added book gets its title translated as it arrives,
/// chosen on the Import screen and kept in prefs. Off until chosen, since
/// it asks the AI without being told to.
final translateNewTitlesProvider =
    StateNotifierProvider<TranslateNewTitles, bool>(
      (ref) => TranslateNewTitles(ref.watch(sharedPreferencesProvider)),
    );

class TranslateNewTitles extends StateNotifier<bool> {
  TranslateNewTitles(this._prefs) : super(_prefs.getBool(key) ?? false);

  final SharedPreferences _prefs;

  static const key = 'translate_new_titles';

  void set(bool on) {
    state = on;
    _prefs.setBool(key, on);
  }
}

class BookTitles extends StateNotifier<BookTitlesState> {
  BookTitles(this._ref) : super(const BookTitlesState());

  final Ref _ref;
  final _waiting = <String>{};
  final _asked = <String>{};
  Future<void>? _working;
  CancelToken? _cancel;

  /// Translates the titles of [bookIds] that have none. Books asked for
  /// already are not asked for twice.
  Future<void> translate(Iterable<String> bookIds) {
    final fresh = bookIds.toSet().difference(_asked);
    if (fresh.isNotEmpty) {
      _waiting.addAll(fresh);
      _asked.addAll(fresh);
      state = BookTitlesState(
        busy: true,
        done: _working == null ? 0 : state.done,
        total: _asked.length,
        error: _working == null ? null : state.error,
      );
      _working ??= _work();
    }
    return _working ?? Future.value();
  }

  /// [translate] for a book just added, when the Import screen's switch
  /// asks for it.
  void onBookAdded(String bookId) {
    if (_ref.read(translateNewTitlesProvider)) unawaited(translate([bookId]));
  }

  void dismissError() {
    if (!state.busy) state = const BookTitlesState();
  }

  /// Drops what waits and stops the request going on; nothing is written
  /// afterwards.
  Future<void> stopAll() async {
    _waiting.clear();
    _cancel?.cancel();
    await _working?.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  Future<void> _work() async {
    // Lets [translate] return first, so its caller sees it busy.
    await null;
    final cancel = _cancel = CancelToken();
    BackgroundWork.instance.hold(this, 'Translating book titles');
    String? error;
    var left = 0;
    try {
      while (mounted && _waiting.isNotEmpty) {
        final ids = {..._waiting};
        _waiting.clear();
        for (final (pair, books) in await _byLanguage(ids)) {
          for (var i = 0; i < books.length; i += bookTitlesPerRequest) {
            final chunk = books.skip(i).take(bookTitlesPerRequest).toList();
            left += chunk.length - await _request(chunk, pair, cancel);
            if (!mounted || cancel.isCancelled) return;
            state = BookTitlesState(
              busy: true,
              done: state.done + chunk.length,
              total: _asked.length,
            );
          }
        }
      }
      if (left > 0) {
        error = left == 1
            ? 'The model gave no title for 1 book.'
            : 'The model gave no title for $left books.';
      }
    } catch (e, st) {
      if (!cancel.isCancelled) {
        AppLogger().w(
          'Could not translate the library\'s titles',
          error: e,
          stackTrace: st,
        );
        error = e is StateError ? e.message : '$e';
      }
    } finally {
      BackgroundWork.instance.release(this);
      _working = null;
      _cancel = null;
      _waiting.clear();
      _asked.clear();
      if (mounted) state = BookTitlesState(error: error);
    }
  }

  /// The books of [ids] that still need a title, grouped by language.
  Future<List<(LanguagePair, List<BookToTitle>)>> _byLanguage(
    Set<String> ids,
  ) async {
    final db = _ref.read(databaseProvider);
    final target = _ref.read(targetLanguageProvider);
    final glossary = GlossaryRepository(database: db);
    final groups = <String, (LanguagePair, List<BookToTitle>)>{};
    for (final id in ids) {
      final book = await db.booksDao.getBook(id);
      if (book == null || !titleNeedsTranslation(book, target)) continue;
      final pair = languagesOf(book, target);
      final names = TranslationEngine.filterRelevantGlossary(
        japaneseText: book.title,
        fullGlossary: await glossary.fetchGlossary(projectId: book.projectId),
      );
      (groups[pair.source.code] ??= (
        pair,
        [],
      )).$2.add((book: book, glossary: names));
    }
    return groups.values.toList();
  }

  /// Returns how many of [books] have a title now.
  Future<int> _request(
    List<BookToTitle> books,
    LanguagePair pair,
    CancelToken cancel,
  ) async {
    final ai = _ref.read(aiServiceProvider);
    if (ai == null) throw StateError('No model is chosen in Settings.');
    final titles = await translateBookTitles(
      ai,
      books,
      languages: pair,
      cancelToken: cancel,
    );
    if (cancel.isCancelled) return 0;
    final dao = _ref.read(databaseProvider).booksDao;
    for (final MapEntry(key: id, value: title) in titles.entries) {
      final now = await dao.getBook(id);
      if (now == null || (now.translatedTitle ?? '').trim().isNotEmpty) {
        continue;
      }
      await dao.setTranslatedTitle(id, title);
    }
    return titles.length;
  }
}
