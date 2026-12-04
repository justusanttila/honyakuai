/// Estimates how far the running batch has got while its answer streams, so
/// the progress bar can move between batch boundaries.
///
/// Only the translated page text counts. Thinking, prose around a tool call,
/// glossary entries and metadata (titles, author) never move the bar.
library;

/// Counts the characters of translated text inside a streamed answer.
///
/// Feed it the answer's JSON (tool call arguments, or a model's JSON reply)
/// piece by piece. It counts the characters of string values that sit under
/// the top-level `pages` or `content` key, which is where the translation
/// tools put each page. Everything else, such as `glossary_entries`, is
/// skipped. Escapes count as the one character they stand for.
class TranslatedTextCounter {
  static const Set<String> translatedKeys = {'pages', 'content'};

  final List<_Frame> _stack = [];
  final StringBuffer _key = StringBuffer();
  bool _inString = false;
  bool _stringIsKey = false;
  bool _counting = false;
  bool _escape = false;
  int _unicodeLeft = 0;

  /// Translated characters seen so far.
  int characters = 0;

  void add(String piece) {
    for (var i = 0; i < piece.length; i++) {
      final c = piece[i];
      if (_inString) {
        if (_unicodeLeft > 0) {
          _unicodeLeft--;
          continue;
        }
        if (_escape) {
          _escape = false;
          if (c == 'u') _unicodeLeft = 4;
          if (_stringIsKey) {
            _key.write(c);
          } else if (_counting) {
            characters++;
          }
          continue;
        }
        if (c == r'\') {
          _escape = true;
        } else if (c == '"') {
          _inString = false;
          if (_stringIsKey && _stack.isNotEmpty) {
            _stack.last.key = _key.toString();
          }
        } else if (_stringIsKey) {
          _key.write(c);
        } else if (_counting) {
          characters++;
        }
        continue;
      }
      switch (c) {
        case '{':
          _stack.add(_Frame(isObject: true));
        case '[':
          _stack.add(_Frame(isObject: false));
        case '}' || ']':
          if (_stack.isNotEmpty) _stack.removeLast();
        case ',':
          if (_stack.isNotEmpty && _stack.last.isObject) {
            _stack.last.expectKey = true;
          }
        case ':':
          if (_stack.isNotEmpty && _stack.last.isObject) {
            _stack.last.expectKey = false;
          }
        case '"':
          _inString = true;
          _escape = false;
          _unicodeLeft = 0;
          _stringIsKey =
              _stack.isNotEmpty && _stack.last.isObject && _stack.last.expectKey;
          _key.clear();
          _counting =
              !_stringIsKey &&
              _stack.isNotEmpty &&
              _stack.first.isObject &&
              translatedKeys.contains(_stack.first.key);
      }
    }
  }
}

class _Frame {
  _Frame({required this.isObject}) : expectKey = isObject;

  final bool isObject;
  bool expectKey;
  String? key;
}

/// Roughly how many characters of Japanese text an HTML page holds: tags,
/// furigana and whitespace are left out, and an entity counts as one.
int sourceTextCharacters(String html) {
  final text = html
      .replaceAll(RegExp(r'<(rt|rp)\b[^>]*>.*?</\1>', dotAll: true), '')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'&#?\w+;'), '_')
      .replaceAll(RegExp(r'\s+'), '');
  return text.length;
}

/// Turns translated characters into a share of the running batch.
///
/// The expected length of the English is the batch's Japanese length times
/// a ratio: [defaultRatio] until a batch of this run has finished, then the
/// ratio measured over the run's finished batches.
class BatchProgressEstimator {
  BatchProgressEstimator({this.startRatio = defaultRatio});

  /// English characters (spaces and Markdown included) per Japanese one.
  static const double defaultRatio = 2.5;

  /// Translated characters per source character until a batch has
  /// finished: [defaultRatio] for Japanese into English, otherwise the
  /// languages' [LanguagePair.lengthRatio].
  final double startRatio;

  /// The share a batch never passes until it is done, so the bar stops short
  /// of the next batch boundary.
  static const double cap = 0.95;

  int _measuredSource = 0;
  int _measuredTranslated = 0;

  double get ratio => _measuredSource > 0 && _measuredTranslated > 0
      ? _measuredTranslated / _measuredSource
      : startRatio;

  /// The share of a batch with [sourceCharacters] of Japanese that
  /// [translatedCharacters] of English stand for, from 0 to [cap].
  double share(int sourceCharacters, int translatedCharacters) {
    if (sourceCharacters <= 0 || translatedCharacters <= 0) return 0;
    final expected = sourceCharacters * ratio;
    final share = translatedCharacters / expected;
    return share > cap ? cap : share;
  }

  /// Learns from a finished batch.
  void record(int sourceCharacters, int translatedCharacters) {
    if (sourceCharacters <= 0 || translatedCharacters <= 0) return;
    _measuredSource += sourceCharacters;
    _measuredTranslated += translatedCharacters;
  }

  int _timedSource = 0;
  Duration _timed = Duration.zero;

  /// Whether a finished batch has taught how long a batch takes.
  bool get knowsDuration => _timedSource > 0 && _timed > Duration.zero;

  /// The share of a batch with [sourceCharacters] of Japanese that
  /// [elapsed] stands for, from the time this run's finished batches took
  /// per character; 0 until one has finished. For providers that send a
  /// tool call's text only once it is complete, so nothing streams to count.
  double timeShare(int sourceCharacters, Duration elapsed) {
    if (sourceCharacters <= 0 || !knowsDuration) return 0;
    final expected =
        _timed.inMilliseconds * sourceCharacters / _timedSource;
    if (expected <= 0) return 0;
    final share = elapsed.inMilliseconds / expected;
    return share > cap ? cap : share;
  }

  /// Learns how long a finished batch with [sourceCharacters] took.
  void recordDuration(int sourceCharacters, Duration took) {
    if (sourceCharacters <= 0 || took <= Duration.zero) return;
    _timedSource += sourceCharacters;
    _timed += took;
  }
}
