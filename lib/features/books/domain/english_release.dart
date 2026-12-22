import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';

/// An English version of a Japanese novel, as MangaUpdates lists it.
class EnglishRelease {
  const EnglishRelease({
    required this.url,
    this.publisher,
    this.official = true,
  });

  /// Its page on MangaUpdates, which the app links to as the source.
  final String url;

  /// Who publishes it in English, for an official one, when known.
  final String? publisher;

  /// Licensed, rather than translated by fans.
  final bool official;

  String get label => !official
      ? 'Fan translation'
      : publisher == null
      ? 'Official English'
      : 'Official English: $publisher';

  Map<String, Object?> toJson() => {
    'url': url,
    'publisher': ?publisher,
    'official': official,
  };

  static EnglishRelease? fromJson(Object? json) => json is Map
      ? EnglishRelease(
          url: '${json['url']}',
          publisher: json['publisher'] as String?,
          official: json['official'] == true,
        )
      : null;
}

/// A title as it is compared: without case, width, spacing, punctuation,
/// notes in 【】 and MangaUpdates' "(Novel)".
String comparableTitle(String title) {
  final narrow = String.fromCharCodes([
    for (final rune in title.runes)
      rune >= 0xFF01 && rune <= 0xFF5E ? rune - 0xFEE0 : rune,
  ]).toLowerCase();
  return narrow
      .replaceAll(RegExp(r'【[^】]*】'), '')
      .replaceAll(RegExp(r'\((?:novel|light novel|web novel|小説)\)'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
}

/// Looks up on MangaUpdates whether a Japanese novel has an English version.
///
/// It is asked by the Japanese title and answers with whatever is similar,
/// so only a novel of the same title counts; a spin-off has a longer one.
/// No match says nothing: its list has gaps. Answers are kept for
/// [keep], also that there was none.
class EnglishReleaseLookup {
  EnglishReleaseLookup(
    this._prefs, {
    Dio? dio,
    DateTime Function()? clock,
    this.pause = const Duration(seconds: 1),
  }) : _clock = clock ?? DateTime.now,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 20),
               headers: {'User-Agent': 'HonyakuAI (+https://anttila.dev)'},
             ),
           );

  final SharedPreferences _prefs;
  final Dio _dio;
  final DateTime Function() _clock;

  /// Wait between two requests.
  final Duration pause;

  static const storageKey = 'english_releases';
  static const keep = Duration(days: 30);

  /// Answers kept; the oldest go first.
  static const _maxKept = 600;
  static const _api = 'https://api.mangaupdates.com/v1/series';

  late final Map<String, dynamic> _kept = _read();

  Map<String, dynamic> _read() {
    try {
      final json = jsonDecode(_prefs.getString(storageKey) ?? '{}');
      return json is Map<String, dynamic> ? json : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _queue = Future.value();

  /// The English version of the novel called [title] in Japanese, or null.
  Future<EnglishRelease?> find(String title) {
    final key = comparableTitle(title);
    if (key.length < 2) return Future.value();
    if (_fresh(key) case (final release,)) return Future.value(release);
    // One at a time, however many cards ask.
    final answer = _queue.then((_) => _find(title, key));
    _queue = answer.then((_) {}, onError: (_) {});
    return answer;
  }

  (EnglishRelease?,)? _fresh(String key) {
    final kept = _kept[key];
    if (kept is! Map || kept['at'] is! int) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(kept['at'] as int);
    return _clock().difference(at) > keep
        ? null
        : (EnglishRelease.fromJson(kept['release']),);
  }

  Future<EnglishRelease?> _find(String title, String key) async {
    if (_fresh(key) case (final release,)) return release;
    final EnglishRelease? release;
    try {
      release = await _ask(title, key);
    } catch (e) {
      AppLogger().w('Could not look up an English version', error: e);
      return null; // Asked again next time.
    }
    _kept.remove(key);
    _kept[key] = {
      'at': _clock().millisecondsSinceEpoch,
      if (release != null) 'release': release.toJson(),
    };
    while (_kept.length > _maxKept) {
      _kept.remove(_kept.keys.first);
    }
    await _prefs.setString(storageKey, jsonEncode(_kept));
    return release;
  }

  DateTime? _last;

  Future<void> _wait() async {
    final last = _last;
    if (last != null) {
      final left = pause - DateTime.now().difference(last);
      if (left > Duration.zero) await Future<void>.delayed(left);
    }
    _last = DateTime.now();
  }

  Future<EnglishRelease?> _ask(String title, String key) async {
    await _wait();
    final found = await _dio.post<dynamic>(
      '$_api/search',
      data: {
        'search': title.replaceAll(RegExp(r'【[^】]*】'), '').trim(),
        'type': ['Novel'],
        'perpage': 10,
      },
    );
    final results = (found.data as Map)['results'] as List? ?? const [];
    for (final result in results) {
      if (result is! Map) continue;
      final record = result['record'];
      if (record is! Map) continue;
      final titles = ['${result['hit_title']}', '${record['title']}'];
      if (!titles.any((t) => comparableTitle(t) == key)) continue;
      await _wait();
      final res = await _dio.get<dynamic>('$_api/${record['series_id']}');
      return releaseOf(res.data as Map);
    }
    return null;
  }

  /// What a series' page says of an English version, or null when it has
  /// none: neither licensed nor any chapter translated.
  static EnglishRelease? releaseOf(Map<dynamic, dynamic> series) {
    final url = '${series['url'] ?? ''}';
    if (url.isEmpty) return null;
    final english = [
      for (final p in series['publishers'] as List? ?? const [])
        if (p is Map && p['type'] == 'English') '${p['publisher_name']}',
    ].firstOrNull;
    if (series['licensed'] == true || english != null) {
      return EnglishRelease(url: url, publisher: english);
    }
    final chapters = series['latest_chapter'];
    return chapters is num && chapters > 0
        ? EnglishRelease(url: url, official: false)
        : null;
  }
}

final englishReleaseLookupProvider = Provider<EnglishReleaseLookup>(
  (ref) => EnglishReleaseLookup(ref.watch(sharedPreferencesProvider)),
);

/// The English version of the novel with this Japanese title.
final englishReleaseProvider = FutureProvider.family<EnglishRelease?, String>(
  (ref, title) => ref.watch(englishReleaseLookupProvider).find(title),
);
