/// Estimates how far the running batch has got while its answer streams, so
/// the progress bar can move between batch boundaries.
///
/// Only the translated page text counts. Thinking, prose around a tool call,
/// glossary entries and metadata (titles, author) never move the bar.
library;

import 'dart:math' show exp, max, min;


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

/// Turns the translated text streamed so far into a share of the running
/// batch, by comparing the tokens written with the tokens the batch was
/// expected to take.
///
/// The written text arrives as characters; [tokensPerCharacter] of the
/// target language turns them into tokens. The estimate is corrected by
/// what this run's finished batches really wrote against theirs.
class BatchProgressEstimator {
  BatchProgressEstimator({this.tokensPerCharacter = defaultTokensPerCharacter});

  /// cl100k tokens per character of English.
  static const double defaultTokensPerCharacter = 0.23;

  /// Tokens per character of the target language's text.
  final double tokensPerCharacter;

  /// The share a batch never passes until it is done, so the bar stops short
  /// of the next batch boundary.
  static const double cap = 0.95;

  double _measuredExpected = 0;
  double _measuredWritten = 0;

  /// Tokens written per expected token, over this run's finished batches;
  /// 1 until one has finished.
  double get ratio => _measuredExpected > 0 && _measuredWritten > 0
      ? _measuredWritten / _measuredExpected
      : 1;

  /// The share of a batch expected to take [expectedTokens] that
  /// [translatedCharacters] of translation stand for, from 0 to [cap].
  double share(int expectedTokens, int translatedCharacters) {
    if (expectedTokens <= 0 || translatedCharacters <= 0) return 0;
    final written = translatedCharacters * tokensPerCharacter;
    final share = written / (expectedTokens * ratio);
    return share > cap ? cap : share;
  }

  /// Learns from a finished batch.
  void record(int expectedTokens, int translatedCharacters) {
    if (expectedTokens <= 0 || translatedCharacters <= 0) return;
    _measuredExpected += expectedTokens;
    _measuredWritten += translatedCharacters * tokensPerCharacter;
  }

  int _timedTokens = 0;
  Duration _timed = Duration.zero;

  /// The most of a batch the wait before its text may take, so there is
  /// room left for the bar to follow the text once it streams.
  static const double waitingCap = 0.3;

  /// Whether this run's provider streams the translation as it is written;
  /// null until a batch has finished.
  bool? streams;

  /// The share to show [elapsed] into a batch while none of its text has
  /// arrived (the model is thinking, or its provider sends a tool call only
  /// once it is complete). It creeps towards [waitingCap], and for a
  /// provider known not to stream follows [timeShare] instead.
  double waitingShare(int expectedTokens, Duration elapsed) {
    if (streams == false && knowsDuration) {
      return timeShare(expectedTokens, elapsed);
    }
    if (elapsed <= Duration.zero) return 0;
    return waitingCap * (1 - exp(-elapsed.inMilliseconds / 45000));
  }

  /// The share to show when the text streamed so far makes [streamed] of
  /// the batch (see [share]) and the bar stood at [waited] as it began: the
  /// text moves the bar over what the wait left, so every piece shows.
  double shareAfterWaiting(double waited, double streamed) =>
      waited + (cap - waited) * (streamed / cap);

  /// Whether a finished batch has taught how long a batch takes.
  bool get knowsDuration => _timedTokens > 0 && _timed > Duration.zero;

  /// The share of a batch expected to take [expectedTokens] that [elapsed]
  /// stands for, from the time this run's finished batches took per
  /// expected token; 0 until one has finished. For providers that send a
  /// tool call's text only once it is complete, so nothing streams to count.
  double timeShare(int expectedTokens, Duration elapsed) {
    if (expectedTokens <= 0 || !knowsDuration) return 0;
    final expected = _timed.inMilliseconds * expectedTokens / _timedTokens;
    if (expected <= 0) return 0;
    final share = elapsed.inMilliseconds / expected;
    return share > cap ? cap : share;
  }

  /// Learns how long a finished batch expected to take [expectedTokens]
  /// took.
  void recordDuration(int expectedTokens, Duration took) {
    if (expectedTokens <= 0 || took <= Duration.zero) return;
    _timedTokens += expectedTokens;
    _timed += took;
  }
}

/// How far a translation run is, as a percentage: the expected tokens of
/// the batches it is done with, plus the share of the running batch,
/// against the expected tokens of all its batches.
class RunProgress {
  RunProgress(this.expectedTokens)
    : _average = _averageOf(expectedTokens.values);

  /// The tokens of translation each batch of the run is expected to take,
  /// by its number. A batch it is not known for (the book details, 0) counts
  /// as an average one.
  final Map<int, int> expectedTokens;
  final int _average;

  static int _averageOf(Iterable<int> tokens) {
    final known = tokens.where((t) => t > 0);
    return known.isEmpty ? 1 : known.reduce((a, b) => a + b) ~/ known.length;
  }

  /// The batches the run is done with, translated or failed.
  final Set<int> done = {};

  /// The running batch's number.
  int? running;

  double _shown = 0;

  int _of(int batch) => switch (expectedTokens[batch]) {
    final tokens? when tokens > 0 => tokens,
    _ => _average,
  };

  /// The tokens of translation the running batch is expected to take.
  int get expected => running == null ? 0 : _of(running!);

  /// The percentage with [share] of the running batch done. It never goes
  /// back.
  double percent(double share) {
    final total = expectedTokens.keys.fold(0, (sum, b) => sum + _of(b));
    if (total > 0) {
      final past = done.fold(0, (sum, b) => sum + _of(b));
      _shown = max(_shown, min(100, (past + expected * share) / total * 100));
    }
    return _shown;
  }
}
