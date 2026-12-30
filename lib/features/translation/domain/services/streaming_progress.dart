/// Follows the running batch's answer while it streams, so the progress bar
/// can move with each paragraph the model writes.
///
/// Only the paragraphs of the translation count. Thinking, prose around a
/// tool call, glossary entries and metadata (titles, author) never move the
/// bar.
library;

import 'dart:math' show max, min;

import 'paragraph_markers.dart';

/// Finds the paragraphs a streamed answer has got through.
///
/// Feed it the answer's JSON (tool call arguments, or a model's JSON reply)
/// piece by piece. It reads the string values under the top-level `pages` or
/// `content` key, which is where the translation tools put each page, and
/// looks for the paragraphs' `⟦n⟧` markers in them. A paragraph is finished
/// when the next marker comes or its page ends. A model that leaves the
/// markers out is followed by its lines instead.
class TranslatedParagraphCounter {
  static const Set<String> translatedKeys = {'pages', 'content'};

  final List<_Frame> _stack = [];
  final StringBuffer _key = StringBuffer();
  bool _inString = false;
  bool _stringIsKey = false;
  bool _counting = false;
  bool _escape = false;
  int _unicodeLeft = 0;
  String _unicode = '';

  /// The page's text since its last marker or line break.
  final StringBuffer _line = StringBuffer();

  /// The paragraphs of the last marker, still being written.
  List<int> _writing = const [];
  bool _hasMarkers = false;
  int _lines = 0;

  /// The numbers of the paragraphs written to their end.
  final Set<int> finished = {};

  void add(String piece) {
    for (var i = 0; i < piece.length; i++) {
      final c = piece[i];
      if (_inString) {
        if (_unicodeLeft > 0) {
          _unicode += c;
          if (--_unicodeLeft == 0) {
            final code = int.tryParse(_unicode, radix: 16);
            if (code != null) _character(String.fromCharCode(code));
          }
          continue;
        }
        if (_escape) {
          _escape = false;
          if (c == 'u') {
            _unicodeLeft = 4;
            _unicode = '';
          } else {
            _character(c == 'n' ? '\n' : c);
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
          if (_counting) _endPage();
        } else {
          _character(c);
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
              _stack.isNotEmpty &&
              _stack.last.isObject &&
              _stack.last.expectKey;
          _key.clear();
          _counting =
              !_stringIsKey &&
              _stack.isNotEmpty &&
              _stack.first.isObject &&
              translatedKeys.contains(_stack.first.key);
      }
    }
  }

  /// Takes one character of the string being read.
  void _character(String c) {
    if (_stringIsKey) {
      _key.write(c);
      return;
    }
    if (!_counting) return;
    if (c == '\n') {
      _endLine();
      return;
    }
    _line.write(c);
    if (c != '⟧' && c != ']') return;
    final numbers = ParagraphMarkers.numbersAtEnd(_line.toString());
    if (numbers == null) return;
    if (!_hasMarkers) {
      _hasMarkers = true;
      // Lines before the first marker were no paragraphs.
      finished.clear();
    }
    finished.addAll(_writing);
    _writing = numbers;
    _line.clear();
  }

  void _endLine() {
    if (!_hasMarkers && _line.toString().trim().isNotEmpty) {
      finished.add(++_lines);
    }
    _line.clear();
  }

  void _endPage() {
    _endLine();
    finished.addAll(_writing);
    _writing = const [];
  }
}

class _Frame {
  _Frame({required this.isObject}) : expectKey = isObject;

  final bool isObject;
  bool expectKey;
  String? key;
}

/// Estimates how far a batch is from the time it has taken, for providers
/// that send a tool call only once it is complete (many of Venice's models
/// do), so no paragraph shows until all of them are there.
class BatchTimeEstimator {
  /// The share the time alone never passes, so the bar stops short of the
  /// next batch.
  static const double cap = 0.95;

  int _paragraphs = 0;
  Duration _took = Duration.zero;

  /// Whether this run's provider sends the translation as it is written;
  /// null until a batch has shown it.
  bool? streams;

  /// The share of a batch of [paragraphs] that [elapsed] stands for, from
  /// what this run's finished batches took. It is 0 while the provider isn't
  /// known to keep its answers back: then the paragraphs move the bar.
  double share(int paragraphs, Duration elapsed) {
    if (streams != false || paragraphs <= 0 || _took <= Duration.zero) return 0;
    final expected = _took.inMilliseconds * paragraphs / _paragraphs;
    return min(cap, elapsed.inMilliseconds / expected);
  }

  /// Learns from a finished batch of [paragraphs] that took [took], the
  /// paragraphs arriving over [arriving] of it. One or two paragraphs may
  /// come at once from any provider, so they don't say whether it streams.
  void record(
    int paragraphs,
    Duration took, {
    Duration arriving = Duration.zero,
  }) {
    if (paragraphs <= 0 || took.inMilliseconds <= 0) return;
    _paragraphs += paragraphs;
    _took += took;
    if (paragraphs > 2) {
      streams = arriving >= const Duration(milliseconds: 500);
    }
  }
}

/// How far a translation run is, as a percentage: the paragraphs it is done
/// with against all it translates.
class RunProgress {
  RunProgress(this.paragraphs);

  /// How many paragraphs each batch of the run has, by its number. Batches
  /// with none (the book details and titles) don't count, unless the run has
  /// nothing else: then each counts as one.
  final Map<int, int> paragraphs;

  late final bool _onlyDetails = paragraphs.values.every((count) => count == 0);

  /// The batches the run is done with, translated or failed.
  final Set<int> done = {};

  /// The running batch's number.
  int? running;

  double _shown = 0;

  int _of(int batch) => switch (paragraphs[batch]) {
    null => 0,
    final count => _onlyDetails ? 1 : count,
  };

  /// How many paragraphs the running batch has.
  int get expected => paragraphs[running] ?? 0;

  /// The percentage with [share] of the running batch done. It never goes
  /// back.
  double percent(double share) {
    final total = paragraphs.keys.fold(0, (sum, b) => sum + _of(b));
    if (total > 0) {
      final past = done.fold(0, (sum, b) => sum + _of(b));
      final now = running == null || done.contains(running)
          ? 0
          : _of(running!) * share;
      _shown = max(_shown, min(100, (past + now) / total * 100));
    }
    return _shown;
  }
}
