import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../../services/app_logger.dart';
import '../../reader/domain/reader_document.dart';
import '../data/speech_output.dart';
import 'listening_settings.dart';
import 'listening_text.dart';

enum ListeningStatus {
  off,

  /// Loading the voices, or making the first sentences.
  preparing,
  playing,
  paused,
}

/// A place in the book: a block of a chapter and how far into it.
typedef ListeningPlace = ({String chapter, int block, int offset});

/// How well the device keeps up with the voice.
enum ListeningPace {
  good('Runs well on this device'),
  tight('Might be slow at some points'),
  slow('Too slow for listening on this device');

  const ListeningPace(this.label);

  final String label;

  /// For a device that makes [times] seconds of speech in a second. A tablet
  /// that makes 1.5 reads without a stop.
  static ListeningPace of(double times) => times >= 1.2
      ? good
      : times >= 1
      ? tight
      : slow;
}

/// About how many letters a voice reads in a second at its own pace, until it
/// has read enough to tell.
const _lettersPerSecond = 15.0;

/// Paused sooner than this into a sentence, the voice goes back to the one
/// before it.
const _leastHeardAgain = Duration(seconds: 2);

/// Reads the open book aloud from a place on, one chapter after another,
/// until it is stopped or comes to something that isn't translated.
///
/// It holds no pages: it says which words the voice is at, and the reader
/// marks them and turns the pages.
class BookListening extends ChangeNotifier {
  BookListening({
    required this.output,
    required this.book,
    required this.load,
    required this.settings,
    this.spellings,
    this.onMoved,
    this.renew,
    this.waitForNext,
  });

  final SpeechOutput output;
  final ReaderBook? Function() book;

  /// A chapter with its text, or null when it can't be read.
  final Future<ReaderChapter?> Function(ReaderChapter listed) load;
  final ListeningSettings Function() settings;

  /// The words the user wrote out as they sound, looked up at every start.
  final Future<Map<String, String>> Function()? spellings;

  /// Called several times a second while the voice speaks, as it moves on
  /// within a sentence.
  final VoidCallback? onMoved;

  /// Has [book] give what is stored by now, before the chapter after the one
  /// that was read is looked for.
  final Future<void> Function()? renew;

  /// Waits a moment if the chapter after one, [next] in the book or null when
  /// it has none yet, is on its way: being loaded or translated. False when
  /// it isn't.
  final Future<bool> Function(ReaderChapter? next)? waitForNext;

  /// How long the voice waits for a chapter that is on its way.
  static const _longestWait = Duration(minutes: 15);

  ListeningStatus _status = ListeningStatus.off;
  ListeningStatus get status => _status;
  bool get isOn => _status != ListeningStatus.off;

  /// Why the voice stopped by itself, until the next start.
  String? get message => _message;
  String? _message;

  /// Whether [message] tells of something that went wrong.
  bool get failed => _failed;
  bool _failed = false;

  /// How many seconds of speech are made in a second, once some are. After a
  /// change of voice or speed it is as before until the new one is known.
  double? get pace => _madeIn == Duration.zero
      ? _paceBefore
      : _spoken.inMicroseconds / _madeIn.inMicroseconds;
  double? _paceBefore;

  /// How well the device keeps up, once that is known. Null for the voice of
  /// a service.
  ListeningPace? get keepsUp => switch (pace) {
    final pace? when _chosen.service == null => ListeningPace.of(pace),
    _ => null,
  };

  void _measureAgain() {
    _paceBefore = pace;
    _spoken = _madeIn = Duration.zero;
  }

  Duration _spoken = Duration.zero;
  Duration _madeIn = Duration.zero;

  /// What the voice has read, and how long it took.
  int _lettersRead = 0;
  Duration _readFor = Duration.zero;

  /// How many letters it reads in a second, and in which chapter that was
  /// worked out. It stays the same through a chapter, so that the chapter's
  /// length does too.
  double _rate = _lettersPerSecond;
  String? _rateOf;

  /// How many sentences the voice has come to since the latest start.
  int _reachedSince = 0;

  /// Where each sentence that was made lies, until the voice has read it.
  final _places = Map<SpokenSentence, _Spoken>.identity();
  _Spoken? _current;

  /// The chapters whose text changed since the voice took it, by their keys.
  final _changed = <String, ListeningText>{};

  /// Counts the starts and stops; whatever an earlier one still had going
  /// ends when it sees that it isn't the latest.
  int _run = 0;

  /// The voice and speed of the latest start.
  ListeningSettings _chosen = const ListeningSettings();

  /// The sentences that were read, or a few short ones that were read
  /// together. Going back starts where one of them did, so that it is the
  /// same audio.
  final _heard = <_Spoken>[];
  Future<void>? _playing;
  Timer? _watch;
  String? _ending;
  bool _disposed = false;

  /// The chapter being read and the words of it the voice is at, for the
  /// page to mark. Paused, they are those it goes on with.
  ({String chapter, List<SpokenRange> ranges})? get words {
    final current = _marked;
    if (current == null) return null;
    return (
      chapter: current.text.chapter,
      ranges: current.text.rangesOf(current.start, current.end),
    );
  }

  _Spoken? get _marked =>
      _status == ListeningStatus.paused ? _goesOnAt ?? _current : _current;

  /// About where in the book the voice is. A long sentence can go over to
  /// the next page, and this goes with it.
  ListeningPlace? get place {
    final current = _current;
    if (current == null) return null;
    final (:block, :offset) = current.text.placeAt(_letterOf(current));
    return (chapter: current.text.chapter, block: block, offset: offset);
  }

  /// The letter of the chapter's text the voice is at.
  int _letterOf(_Spoken current) {
    final length = current.end - current.start;
    // The last letter is still on the sentence's own page.
    return current.start + (length * _heardOfIt).floor().clamp(0, length - 1);
  }

  double get _heardOfIt =>
      _status == ListeningStatus.preparing || _remakes || _tries
      ? 0
      : output.heard;

  /// About how far into the chapter the voice is and how long the chapter
  /// takes to read, going by its letters. Null before the first word.
  ({Duration at, Duration length})? get progress {
    final current = _current ?? _held;
    if (current == null) return null;
    return (
      at: _timeOf(_letterOf(current)),
      length: _timeOf(current.text.text.length),
    );
  }

  Duration _timeOf(int letters) =>
      Duration(milliseconds: (letters * 1000 / _rate).round());

  /// The chapter being read, or about to be, also while a sample is
  /// read in between.
  String? get chapter => (_current ?? _held)?.text.chapter ?? _startsIn;
  String? _startsIn;

  /// Whether a pause was asked for before the first word came.
  bool _pausesAtStart = false;

  /// Whether the voice speaks, or will as soon as it can.
  bool get isGoing =>
      isOn && _status != ListeningStatus.paused && !_pausesAtStart;

  /// Reads from [from] on: from the sentence that has it, or with [page],
  /// for the top of a page, from the first one that starts there.
  Future<void> start(ListeningPlace from, {bool page = false}) {
    _current = null;
    _startsIn = from.chapter;
    final firstOf = _from(from, page: page);
    final playing = _play((run) => _sentences(run, from.chapter, firstOf));
    unawaited(_waitFor(_run, from.chapter, firstOf));
    return playing;
  }

  /// Finds the sentence the voice of [run] begins with while it is still
  /// made, so that the buttons and a voice tried meanwhile know the place.
  Future<void> _waitFor(
    int run,
    String key,
    int Function(ListeningText text) firstOf,
  ) async {
    try {
      final first = await _find(key, firstOf);
      if (run != _run || first == null || _current != null) return;
      if (_status != ListeningStatus.preparing) return;
      _current = first;
      notifyListeners();
    } catch (_) {
      // The voice comes upon it too, and says so.
    }
  }

  static int Function(ListeningText) _from(
    ListeningPlace from, {
    required bool page,
  }) =>
      (text) => page
      ? text.sentenceFrom(from.block, from.offset)
      : text.sentenceAt(from.block, from.offset);

  /// Gets the voice ready to read from [from] on, as [start] does, and waits
  /// there: nothing is heard until it goes on.
  Future<void> getReady(ListeningPlace from, {bool page = false}) async {
    final run = ++_run;
    _tries = false;
    _aside = null;
    _held = null;
    _message = null;
    _failed = false;
    _current = null;
    _startsIn = from.chapter;
    _status = ListeningStatus.preparing;
    _pausesAtStart = true;
    _remakes = true;
    _readying = run;
    notifyListeners();
    try {
      await _halt();
      final first = await _find(from.chapter, _from(from, page: page));
      if (run != _run) return;
      if (first == null) {
        _end(message: 'There is nothing to read aloud from here on.');
        return;
      }
      _current ??= first;
      notifyListeners();
      await _open(run);
      if (run != _run) return;
      final goes = !_pausesAtStart;
      _pausesAtStart = false;
      _status = ListeningStatus.paused;
      if (goes) {
        resume();
      } else {
        _makeSoon();
        notifyListeners();
      }
    } catch (e, st) {
      if (run != _run) return;
      AppLogger().e('The voice did not get ready', error: e, stackTrace: st);
      _end(message: 'The voice could not be loaded: $e', failed: true);
    } finally {
      if (_readying == run) _readying = null;
    }
  }

  /// The [_run] of [getReady] while it is at work.
  int? _readying;

  /// Whether the voice itself is being loaded.
  bool get isLoading => _loading == _run;
  int? _loading;

  Future<void> _open(int run) async {
    _choose(settings());
    _loading = run;
    _loaded = true;
    _unloadLater();
    try {
      await output.open(
        _chosen,
        spellings: await spellings?.call() ?? const {},
      );
    } finally {
      if (_loading == run) _loading = null;
    }
  }

  /// The first sentence from [firstOf] of the chapter [key] on, or in the
  /// chapters after it. Null when what comes next isn't translated.
  Future<_Spoken?> _find(
    String key,
    int Function(ListeningText text) firstOf,
  ) async {
    final chapters = book()?.chapters ?? const [];
    var from = firstOf;
    final index = chapters.indexWhere((chapter) => chapter.key == key);
    if (index < 0) return null;
    for (final listed in chapters.skip(index)) {
      if (listed.isMissing) return null;
      final text = await _textOf(listed);
      final start = from(text);
      if (start < text.text.length) return _sentenceOf(text, start);
      if (!text.isComplete) return null;
      from = _firstOf;
    }
    return null;
  }

  /// The text of [chapter] is another one now, after an edit or a translation.
  /// The voice stays with its sentence there. The one being heard is read to
  /// its end, and what follows as it is now.
  void textChanged(ReaderChapter chapter) {
    if (!isOn) return;
    final text = _changed[chapter.key] = ListeningText.of(chapter);
    _held = _asNow(_held);
    final marked = _marked;
    if (marked == null || marked.text.chapter != chapter.key) return;
    if (_status == ListeningStatus.paused && _isEdited(marked.text)) {
      _waitAt(text, _asNow(marked)!.start);
      return;
    }
    _current = _asNow(_current);
    notifyListeners();
  }

  /// Whether what was read of [text] isn't in the chapter any more as it was.
  /// More that is translated after it changes nothing before.
  bool _isEdited(ListeningText text) =>
      !(_changed[text.chapter]?.text.startsWith(text.text) ?? true);

  /// [spoken] where it is in the chapter's text of now.
  _Spoken? _asNow(_Spoken? spoken) {
    final text = _changed[spoken?.text.chapter];
    if (spoken == null || text == null || identical(text, spoken.text)) {
      return spoken;
    }
    if (text.text.isEmpty) return spoken;
    final start = text.sentenceHolding(
      text.indexFrom(spoken.text, spoken.start),
    );
    return _Spoken(
      text,
      start,
      max(text.endOf(start), text.indexFrom(spoken.text, spoken.end)),
      spoken.length,
    );
  }

  static int _firstOf(ListeningText text) =>
      text.sentenceAfter(0) ?? text.text.length;

  static _Spoken _sentenceOf(ListeningText text, int start) =>
      _Spoken(text, start, text.endOf(start));

  /// Reads [sample] with the voice and speed chosen now, to hear them and to
  /// see whether the device keeps up. The book waits meanwhile, and is paused
  /// where it was once the sample is over.
  Future<void> tryVoice(String sample) {
    if (!_tries) _held = _current;
    _tries = true;
    _aside = null;
    _goesOnAfter = false;
    _current = null;
    _startsIn = null;
    _measureAgain();
    return _play((run) => _read(run, sample), sample: true);
  }

  /// Reads [text], which isn't in the book, a little lower than the book is
  /// read. The book waits meanwhile. Afterwards it goes on where it was if it
  /// was being read, and stays paused if it wasn't. [id] tells the text from
  /// others ([aside]).
  ///
  /// With [givesWay] it only fills the time until something else is read in
  /// between, which may break it off.
  ///
  /// Gives back whether it was read to its end.
  Future<bool> readAside(
    Object id,
    String text, {
    bool givesWay = false,
  }) async {
    if (!_tries) {
      // Without a place in the book there would be no way back to it.
      if (_current == null) return false;
      _held = _current;
      _goesOnAfter = isGoing;
    }
    _tries = true;
    _aside = id;
    _asideGivesWay = givesWay;
    _current = null;
    _startsIn = null;
    return _play((run) => _read(run, text, aside: true), sample: true);
  }

  /// What is read in between by [readAside], or null.
  Object? get aside => _aside;
  Object? _aside;

  /// Whether what is read in between only fills the time until more comes.
  bool get givesWay => _aside != null && _asideGivesWay;
  bool _asideGivesWay = false;

  /// Whether the book goes on by itself once the text in between is over.
  bool _goesOnAfter = false;

  /// Ends the text in between, if one is read, as if it had been read to its
  /// end. Paused, the book stays so too.
  Future<void> endAside() async {
    if (_aside != null) await endSample();
  }

  /// Whether a sample or a text in between is read, rather than the book.
  bool get isTrying => _tries;
  bool _tries = false;

  /// The sentence of the book that waits for the sample.
  _Spoken? _held;

  /// Whether the sentence has to be made again before a pause is over: its
  /// audio is gone, or in another voice.
  bool _remakes = false;

  /// Ends the sample; the book, if it was being read, is paused again.
  Future<void> endSample() async {
    if (!_tries) return;
    _run++;
    _end(goesBack: true);
    await _halt();
  }

  /// Whether it was read to its end, and not stopped or gone over.
  Future<bool> _play(
    Stream<SpokenSentence> Function(int run) sentences, {
    bool sample = false,
  }) async {
    final run = ++_run;
    if (!sample) {
      _tries = false;
      _aside = null;
      _held = null;
    }
    _remakes = false;
    _message = null;
    _failed = false;
    _pausesAtStart = false;
    _status = ListeningStatus.preparing;
    notifyListeners();
    try {
      await _halt();
      if (run != _run) return false;
      await _open(run);
      if (run != _run) return false;
      _places.clear();
      _reachedSince = 0;
      _ending = null;
      _watch = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (run == _run) _look();
      });
      final playing = output.play(
        sentences(run),
        onStart: (sentence) {
          if (run == _run) _reached(sentence);
        },
      );
      _playing = playing.then((_) {}, onError: (_) {});
      await playing;
      if (run != _run) return false;
      _end(message: _ending, goesBack: true);
      return true;
    } catch (e, st) {
      if (run != _run) return false;
      AppLogger().e('Reading aloud failed', error: e, stackTrace: st);
      _end(message: 'Reading aloud stopped: $e', failed: true, goesBack: true);
      return false;
    }
  }

  /// Another voice or speed takes another time for the chapter.
  void _choose(ListeningSettings settings) {
    final was = _chosen;
    _chosen = settings;
    if (_rateOf != null &&
        was.speed == settings.speed &&
        was.service == settings.service &&
        was.device.id == settings.device.id &&
        was.voice == settings.voice &&
        was.onlineVoice?.voice.id == settings.onlineVoice?.voice.id) {
      return;
    }
    _lettersRead = 0;
    _readFor = Duration.zero;
    _rateOf = null;
  }

  Stream<SpokenSentence> _read(
    int run,
    String text, {
    int from = 0,
    bool aside = false,
  }) async* {
    await for (final sentence in output.read(
      text,
      _chosen,
      from: from,
      lower: aside,
    )) {
      if (run != _run) return;
      // What was still in memory says nothing about the device.
      if (sentence.madeIn > const Duration(milliseconds: 20)) {
        _spoken += sentence.audio.duration + sentence.pauseAfter;
        _madeIn += sentence.madeIn;
      }
      yield sentence;
    }
    // The caller goes on to the next chapter, if there is one.
  }

  Stream<SpokenSentence> _sentences(
    int run,
    String from,
    int Function(ListeningText text) firstOf,
  ) async* {
    final index = book()?.indexOfKey(from) ?? -1;
    if (index < 0) return;
    final listed = book()!.chapters[index];
    if (listed.isMissing) {
      _finish('The next chapter is not translated yet.');
      return;
    }
    ListeningText? text = await _textOf(listed);
    var start = firstOf(text);
    while (text != null && run == _run) {
      await for (final sentence in _read(run, text.text, from: start)) {
        _places[sentence] = _Spoken(
          text,
          sentence.start,
          sentence.end,
          sentence.audio.duration + sentence.pauseAfter,
        );
        yield sentence;
      }
      if (run != _run) return;
      if (!text.isComplete) {
        _finish('What comes next is not translated yet.');
        return;
      }
      text = await _after(run, text.chapter);
      start = 0;
    }
  }

  Future<ListeningText> _textOf(ReaderChapter listed) async {
    final chapter = await load(listed);
    if (chapter == null) throw StateError('the chapter could not be opened');
    _changed.remove(listed.key);
    return ListeningText.of(chapter);
  }

  /// The chapter after [key], waited for when it is on its way. Without one
  /// the voice ends there, and says why.
  Future<ListeningText?> _after(int run, String key) async {
    final waiting = Stopwatch()..start();
    var waited = false;
    while (true) {
      // The book may have grown, or chapters moved, since it was read.
      await renew?.call();
      if (run != _run) return null;
      final now = book();
      final at = now?.indexOfKey(key) ?? -1;
      final next = at < 0 ? null : now!.chapters.elementAtOrNull(at + 1);
      final text = next == null || next.isMissing ? null : await _textOf(next);
      if (run != _run) return null;
      if (text != null && text.isComplete) return text;
      if (waiting.elapsed < _longestWait &&
          (await waitForNext?.call(next) ?? false)) {
        waited = true;
        continue;
      }
      if (waited) {
        // It may have come in just after the last look.
        waited = false;
        continue;
      }
      if (run == _run && text == null) {
        _finish(
          next == null
              ? 'That was the end of the book.'
              : next.isAwaited
              ? 'That was the last chapter loaded.'
              : 'The next chapter is not translated yet.',
        );
      }
      return text;
    }
  }

  void _finish(String ending) {
    _ending = ending;
  }

  void _reached(SpokenSentence sentence) {
    final made = _places.remove(sentence);
    final reached = _asNow(made);
    if (made != null && _isEdited(made.text)) {
      // It was made from the words of before.
      _pausesAtStart
          ? _waitAt(reached!.text, reached.start)
          : _goTo(reached!.text, reached.start);
      return;
    }
    if (reached != null) {
      _current = reached;
      _reachedSince++;
      if (_rateOf != reached.text.chapter) {
        _rateOf = reached.text.chapter;
        _rate = _lettersRead < 1000
            ? _lettersPerSecond * _chosen.pace
            : _lettersRead / (_readFor.inMilliseconds / 1000);
      }
      _lettersRead += reached.end - reached.start;
      _readFor += reached.length;
      _heard.add(reached);
      if (_heard.length > 500) _heard.removeAt(0);
    }
    if (_status == ListeningStatus.preparing) {
      _status = ListeningStatus.playing;
      if (_pausesAtStart) {
        _pausesAtStart = false;
        pause();
      }
    }
    _look();
    notifyListeners();
  }

  void _look() {
    if (_status == ListeningStatus.playing) onMoved?.call();
  }

  /// Before the first word it waits with that one, so that a call coming in
  /// meanwhile isn't spoken over.
  void pause() {
    if (_status == ListeningStatus.preparing && !_pausesAtStart) {
      _pausesAtStart = true;
      notifyListeners();
      return;
    }
    if (_status != ListeningStatus.playing) return;
    output.pause();
    _status = ListeningStatus.paused;
    notifyListeners();
  }

  /// The sentence it starts again with after a pause, or null when it goes on
  /// right where it was.
  _Spoken? get _goesOnAt {
    final current = _current;
    if (current == null || _remakes || !settings().goesBack) return null;
    final heard = current.length * _heardOfIt;
    // Nothing was said yet that could be said again.
    if (_reachedSince <= 1 && heard == Duration.zero) return null;
    // Only to what was heard since the start: pausing over and over doesn't
    // lead further and further back.
    return heard < _leastHeardAgain && _reachedSince > 1
        ? _before(current)
        : current;
  }

  /// Goes on after a pause, from the start of the sentence unless the user
  /// chose otherwise.
  void resume() {
    if (_pausesAtStart) {
      _pausesAtStart = false;
      notifyListeners();
      return;
    }
    if (_status != ListeningStatus.paused) return;
    if (_remakes ? _current : _goesOnAt case final from?) {
      _goTo(from.text, from.start);
      return;
    }
    output.resume();
    _status = ListeningStatus.playing;
    notifyListeners();
  }

  void toggle() => isGoing ? pause() : resume();

  /// The chapter after the one being read, unless it isn't translated.
  String? get _nextChapter {
    final now = book();
    final at = now?.indexOfKey(chapter ?? '') ?? -1;
    final next = at < 0 ? null : now!.chapters.elementAtOrNull(at + 1);
    return next == null || next.isMissing ? null : next.key;
  }

  bool get hasNextChapter => _nextChapter != null;

  void nextChapter() {
    if (_nextChapter case final next?) _startChapter(next);
  }

  /// Goes to the start of the chapter, or from there to the one before.
  void previousChapter() {
    final now = book();
    final at = now?.indexOfKey(chapter ?? '') ?? -1;
    if (at < 0) return;
    final current = _current;
    final before = at == 0 ? null : now!.chapters[at - 1];
    final goesBack =
        (current == null ||
            current.text.sentenceBefore(current.start) == null) &&
        before != null &&
        !before.isMissing;
    _startChapter(now!.chapters[goesBack ? at - 1 : at].key);
  }

  void _startChapter(String key) => unawaited(
    isGoing ? start((chapter: key, block: 0, offset: 0)) : _waitIn(key),
  );

  /// Goes to the sentence after the one being read. This and the other ways
  /// to another place only move it while the voice is paused: nothing is
  /// heard until it goes on.
  void next() {
    final current = _marked;
    if (current == null) return;
    final start = current.text.sentenceAfter(current.end);
    // Past the last one the next chapter follows.
    _move(current.text, start ?? current.text.text.length);
  }

  /// Goes to the sentence before the one being read, in the same chapter.
  void previous() {
    final current = _marked;
    if (current == null) return;
    final before = _before(current);
    _move(before.text, before.start);
  }

  /// The sentence before [current]. Short ones that were read together are
  /// read together again.
  _Spoken _before(_Spoken current) {
    final before = current.text.sentenceBefore(current.start) ?? 0;
    return _heard.reversed
            .where(
              (heard) =>
                  heard.text.chapter == current.text.chapter &&
                  heard.text.text == current.text.text &&
                  heard.start <= before &&
                  before < heard.end &&
                  heard.start < current.start,
            )
            .firstOrNull ??
        _sentenceOf(current.text, before);
  }

  /// Goes to the sentence that is about [at] into the chapter ([progress]).
  void seek(Duration at) {
    final current = _current;
    if (current == null) return;
    final letter = (at.inMilliseconds * _rate / 1000).round();
    _move(current.text, current.text.sentenceHolding(letter));
  }

  /// Reads the sentence again, after a change of voice, speed or how a word
  /// is said. Paused, it does so once it goes on.
  void again() {
    final current = _current;
    if (current == null || !isOn) return;
    _measureAgain();
    _move(current.text, current.start);
  }

  void _move(ListeningText text, int start) =>
      isGoing ? _goTo(text, start) : _waitAt(text, start);

  void _goTo(ListeningText text, int start) {
    // Pressed again before the voice is there, the buttons go on from here.
    if (start < text.text.length) _current = _sentenceOf(text, start);
    unawaited(_play((run) => _sentences(run, text.chapter, (_) => start)));
  }

  /// Waits at [start] of [text] instead of where it was paused.
  void _waitAt(ListeningText text, int start) {
    if (start >= text.text.length) {
      final chapters = book()?.chapters ?? const [];
      final at = chapters.indexWhere((chapter) => chapter.key == text.chapter);
      final next = at < 0 ? null : chapters.elementAtOrNull(at + 1);
      if (next != null) unawaited(_waitIn(next.key));
      return;
    }
    _current = _sentenceOf(text, start);
    _remakes = true;
    // The end of a sample doesn't lead back to where the book was before.
    _tries = false;
    _aside = null;
    _held = null;
    // While the voice still loads, it waits here once it has.
    if (_readying != _run) {
      _run++;
      _pausesAtStart = false;
      _status = ListeningStatus.paused;
      unawaited(_halt());
      _makeSoon();
    }
    notifyListeners();
    onMoved?.call();
  }

  /// Waits in the chapter [key], at its start or where [firstOf] says, if it
  /// can be read.
  Future<void> _waitIn(
    String key, [
    int Function(ListeningText text) firstOf = _firstOf,
  ]) async {
    final from = _current;
    try {
      final first = await _find(key, firstOf);
      if (first == null || _disposed || !isOn || isGoing) return;
      // Moved on meanwhile.
      if (!identical(_current, from)) return;
      _waitAt(first.text, first.start);
    } catch (e, st) {
      AppLogger().e('Could not go to the chapter', error: e, stackTrace: st);
    }
  }

  Timer? _making;

  /// Has the device make the sentence it waits at, so that it is heard at
  /// once when it goes on. A service would want to be paid for it.
  void _makeSoon() {
    _making?.cancel();
    if (settings().service != null) return;
    final run = _run;
    _making = Timer(const Duration(milliseconds: 400), () async {
      final current = _current;
      if (run != _run || _status != ListeningStatus.paused || current == null) {
        return;
      }
      try {
        await _halt();
        if (run != _run) return;
        await _open(run);
        if (run != _run) return;
        await _read(run, current.text.text, from: current.start).first;
      } catch (_) {
        // Whatever it is comes up again when it goes on.
      }
    });
  }

  /// Stops, and frees the memory the voices take.
  Future<void> stop() async {
    _run++;
    _end();
    await _unload();
  }

  /// How long the voices stay loaded while nothing is read, also with the
  /// app out of view. They take some hundred megabytes, and little time to
  /// load.
  static const _keptFor = Duration(minutes: 1);

  Timer? _unloading;

  /// Whether the voices were loaded and not let go of since.
  bool _loaded = false;

  @override
  void notifyListeners() {
    _unloadLater();
    super.notifyListeners();
  }

  /// Whatever the user does starts the wait again.
  void _unloadLater() {
    _unloading?.cancel();
    if (!_loaded || _disposed) return;
    if (_rests) _unloading = Timer(_keptFor, () => unawaited(_unload()));
  }

  /// Whether nothing is read, or about to be.
  bool get _rests =>
      _status == ListeningStatus.off || _status == ListeningStatus.paused;

  /// Frees the memory the voices take. A paused book keeps its place, and
  /// loads them once it goes on.
  Future<void> _unload() async {
    if (!_loaded || !_rests) return _halt();
    final run = ++_run;
    _making?.cancel();
    if (_tries) {
      _end(goesBack: true);
    } else if (_status == ListeningStatus.paused) {
      _current = _marked;
      _remakes = true;
    }
    await _halt();
    // Started again meanwhile.
    if (run != _run) return;
    _loaded = false;
    _unloading?.cancel();
    await output.unload();
  }

  /// Stops and frees all the memory this takes.
  Future<void> release() async {
    if (isOn) {
      await stop();
    } else {
      await _halt();
    }
    _loaded = false;
    _unloading?.cancel();
    await output.close();
  }

  /// Nothing is read any more, or, with [goesBack] after a sample, the book
  /// is paused where it was. After a text in between it goes on, unless that
  /// was paused.
  void _end({String? message, bool failed = false, bool goesBack = false}) {
    final held = goesBack ? _held : null;
    final goesOn = _aside != null && _goesOnAfter && isGoing && !failed;
    _held = null;
    _tries = false;
    _aside = null;
    _remakes = held != null;
    _watch?.cancel();
    _watch = null;
    _making?.cancel();
    _places.clear();
    if (held == null) _changed.clear();
    _current = held;
    _startsIn = null;
    _pausesAtStart = false;
    _message = message;
    _failed = failed;
    _status = held == null ? ListeningStatus.off : ListeningStatus.paused;
    if (_disposed) return;
    held != null && goesOn ? resume() : notifyListeners();
  }

  /// Waits until nothing plays.
  Future<void> _halt() async {
    _watch?.cancel();
    _watch = null;
    final playing = _playing;
    if (playing == null) return;
    await output.stop();
    await playing;
    if (identical(_playing, playing)) _playing = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _making?.cancel();
    _unloading?.cancel();
    unawaited(release());
    super.dispose();
  }
}

class _Spoken {
  const _Spoken(this.text, this.start, this.end, [this.length = Duration.zero]);

  final ListeningText text;
  final int start;
  final int end;

  /// How long the voice takes for it, once it is made.
  final Duration length;
}
