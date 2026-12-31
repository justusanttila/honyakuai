part of 'reader_view.dart';

/// What a question asked aloud is about: the sentence the voice was at, and
/// the first and last paragraph of the page.
typedef _AskedAbout = ({
  List<_HeldRange> ranges,
  List<SelectedPassage> passages,
  SelectedPlace? place,
  int first,
  int last,
});

/// Reading the book aloud: the words being read are marked, the pages turn
/// with the voice, and turning one by hand pauses it.
mixin _Listening on ConsumerState<ReaderView> implements UnseenSpeaker {
  /// The voice, made when it is first asked for.
  BookListening? _listening;
  ListeningStatus _voiceWas = ListeningStatus.off;

  /// Whether the pages turn with the voice. Not while the reader has turned
  /// to another one.
  bool _follows = false;

  /// The item of the page view the voice is turning to.
  int? _voiceGoal;

  /// Where the voice has come to while the app is out of view.
  ListeningPlace? _heardUnseen;

  /// Whether the bars go once the voice starts, as they do after the button
  /// in them, but not while its own buttons are being used.
  bool _hidesBars = false;

  /// Looks again whether the page can turn to where the voice waits.
  Timer? _followsSoon;

  /// Whether books are translated to English.
  bool _english = false;

  /// Android's player for the voice, and whether it has the book's cover.
  late final _player = PhonePlayer(
    onPressed: _playerPressed,
    onSeek: _playerDragged,
  );
  bool _hasCover = false;

  _ReaderViewState get _state => this as _ReaderViewState;

  void _openChapter(int index, _Target target, {bool byVoice = false});

  /// The voices only read English, and a book read as is isn't in it.
  bool _canListen(ReaderBook book) => !book.original && _english;

  /// The headphones in the top bar: loads the voice, which then waits at the
  /// top of the page for its play button, or stops it.
  void _headphones() {
    final voice = _listening;
    unawaited(
      voice != null && voice.isOn ? voice.stop() : _listen(plays: false),
    );
  }

  /// Reads aloud from [from], or else from the top of the page shown, or
  /// without [plays] waits there. When the voice still has to be downloaded,
  /// or the service that makes it needs a key, it opens the sheet for that
  /// first.
  Future<void> _listen({ListeningPlace? from, bool plays = true}) async {
    final ready = await _voiceIsReady();
    if (!mounted) return;
    if (!ready) return _showListening(from: from);
    final place = from ?? _topOfPage();
    if (place == null) return;
    _stayWithVoice();
    if (!plays) return _voice.getReady(place, page: from == null);
    _hidesBars = true;
    await _voice.start(place, page: from == null);
  }

  void _stayWithVoice() => _follows = true;

  /// The reader turned to another page, which pauses the voice. Going on
  /// starts from the top of the page then shown ([_toggleVoice]).
  void _turnedByHand() {
    _follows = false;
    _listening?.pause();
  }

  /// Pauses, or goes on: from the top of the page shown when the reader has
  /// turned to another one meanwhile.
  void _toggleVoice() {
    final voice = _listening!;
    if (!voice.isGoing && _awayFromVoice) {
      if (_topOfPage() case final top?) {
        _stayWithVoice();
        unawaited(voice.start(top, page: true));
        return;
      }
    }
    if (!voice.isGoing) _stayWithVoice();
    voice.toggle();
  }

  Future<bool> _voiceIsReady() async {
    final settings = ref.read(listeningSettingsProvider);
    if (settings.service case final service?) {
      if (settings.onlineVoice == null) return false;
      final key = await ref
          .read(settingsServiceProvider)
          .getApiKeyFor(service.id);
      return (key ?? '').isNotEmpty;
    }
    final files = voiceFilesProvider(settings.device);
    if (ref.read(files).isReady) return true;
    return (await ref.read(files.notifier).look()).isReady;
  }

  /// Sees the voices come in while they are downloaded.
  List<ProviderSubscription<VoiceFiles>>? _files;
  final _downloads = <String>{};

  /// Where the sheet that is open was asked to listen from, if not the page.
  ListeningPlace? _listenFrom;

  /// Once the voices are downloaded the player is there, waiting for its play
  /// button, also when the sheet was closed meanwhile.
  void _filesChanged(SpeechModel model, VoiceFiles files) {
    if (files.isDownloading) _downloads.add(model.id);
    if (!files.isReady || !_downloads.remove(model.id)) return;
    if (!mounted) return;
    final settings = ref.read(listeningSettingsProvider);
    if (settings.service != null || settings.device.id != model.id) return;
    // A book that a service was reading goes on in the new voice.
    if (_voice.isOn) return _voice.again();
    _turnOn();
  }

  void _turnOn() => unawaited(_listen(from: _listenFrom, plays: false));

  Future<void> _showListening({ListeningPlace? from}) async {
    _files ??= [
      for (final model in deviceSpeechModels)
        ref.listenManual(
          voiceFilesProvider(model),
          (_, files) => _filesChanged(model, files),
          fireImmediately: true,
        ),
    ];
    _listenFrom = from;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.75,
        child: ListeningSheet(
          bookId: widget.bookId,
          listening: _voice,
          onReady: _turnOn,
          onToggle: _toggleVoice,
          onPrevious: () => _moveVoice(_voice.previous),
          onNext: () => _moveVoice(_voice.next),
        ),
      ),
    );
    _listenFrom = null;
  }

  Future<Pronunciations> get _pronunciations => Pronunciations.ofBook(
    ref.read(databaseProvider),
    widget.bookId,
    voice: ref.read(listeningSettingsProvider).ownWords,
  );

  /// Lets the user write out how [word], read in [sentence], sounds. To hear
  /// it the voice has to be there, so without one the sheet comes first.
  Future<void> _pronounce(String word, String? sentence) async {
    final ready = await _voiceIsReady();
    if (!mounted) return;
    if (!ready) return _showListening();
    final words = await _pronunciations;
    if (!mounted) return;
    await PronunciationDialog.show(
      context,
      words: words,
      listening: _voice,
      word: word,
      sentence: sentence,
    );
  }

  /// The sentence that has [place].
  String? _sentenceAt(ListeningPlace place) {
    final chapter = _state._span?.text;
    if (chapter == null || chapter.key != place.chapter) return null;
    final block = chapter.blocks[place.block];
    if (block is! ReaderTextBlock) return null;
    final text = block.text.plain;
    return splitSentences(
      text,
    ).where((sentence) => place.offset < sentence.end).firstOrNull?.of(text);
  }

  BookListening get _voice => _listening ??= _makeVoice();

  BookListening _makeVoice() {
    if (dictationInBuild) {
      final dictation = ref.read(dictationProvider);
      dictation.addListener(_dictationChanged);
      _dictation = dictation;
    }
    final voice = BookListening(
      output: ref.read(speechOutputProvider)(),
      book: () => _bookNow,
      load: _state._textForSearch,
      settings: () => ref.read(listeningSettingsProvider),
      spellings: () async => (await _pronunciations).spellings,
      onMoved: _followVoice,
      renew: _renewBook,
      waitForNext: _waitForNext,
    )..addListener(_voiceChanged);
    if (_dictation case final dictation?) {
      _edits = EditsAloud(
        voice: voice,
        dictation: dictation,
        canHear: () => !_state._hidden || PhonePlayer.hearsUnseen,
        onAwaitsAnswer: _awaitAnswer,
      )..addListener(_showPlayer);
    }
    return voice;
  }

  /// Asks about the changes the AI proposes after a spoken question.
  EditsAloud? _edits;

  /// Writes down what the reader says, in a build that can.
  Dictation? _dictation;

  /// Whether a question about the page is being spoken or written down.
  bool get _asksAloud =>
      _dictation != null && identical(_dictation!.owner, this);

  /// The voice is quiet while the reader speaks, here or into a field.
  void _dictationChanged() {
    if (!mounted) return;
    if (_edits case final edits? when edits.isRecording) {
      final hears = _dictation!.status == DictationStatus.recording;
      if (hears && !_heardEdits) PhonePlayer.chime();
      _heardEdits = hears;
    } else {
      _heardEdits = false;
    }
    if (_asksAloud && _askedByButton) {
      final was = _dictationWas;
      _dictationWas = _dictation!.status;
      // Only now is anything heard; a Bluetooth headset takes a moment.
      if (was != _dictationWas && _dictationWas == DictationStatus.recording) {
        PhonePlayer.chime();
      }
    }
    if (_asksAloud &&
        _saysMoment &&
        _dictation!.status == DictationStatus.writing) {
      _saysMoment = false;
      // A Bluetooth headset takes a moment to play as before.
      _momentSoon?.cancel();
      _momentSoon = Timer(const Duration(milliseconds: 600), _sayMoment);
    }
    if (_dictation!.status == DictationStatus.starting) {
      _questionBefore = _state._panelKey.currentState?.question;
    }
    if (_dictation!.isIdle) _sendSpoken();
    if (!_dictation!.isIdle && (_listening?.isGoing ?? false)) {
      _listening!.pause();
    }
    _showPlayer();
    setState(() {});
  }

  /// Whether the microphone was on for the answer to a change.
  bool _heardEdits = false;

  /// The question was ended with the headphones: the voice says that it was
  /// heard, as the answer takes a while.
  bool _saysMoment = false;
  Timer? _momentSoon;

  void _sayMoment() {
    final voice = _listening;
    if (!mounted || voice == null || !voice.isOn || voice.isGoing) return;
    if (!_awaitsAnswer) return;
    unawaited(voice.readAside(#moment, 'Just a moment.', givesWay: true));
  }

  /// What was in the panel's field before something was spoken into a field.
  /// The words come into it while they are spoken.
  String? _questionBefore;

  /// The panel whose question is sent once it is there, as a press of the
  /// headphones ended it, and what was in its field before.
  ({SelectionPanelState panel, String before})? _sendsFrom;

  /// A press of the headphones while something is spoken into a field ends it.
  /// A question in the panel is also sent, without looking it over.
  void _endField() {
    if (_dictation!.status != DictationStatus.recording) return;
    final panel = _state._panelKey.currentState;
    final before = _questionBefore;
    _sendsFrom = panel == null || before == null
        ? null
        : (panel: panel, before: before);
    _dictation!.finish();
  }

  void _sendSpoken() {
    final from = _sendsFrom;
    _sendsFrom = null;
    if (from == null) return;
    // The words come into the field right after this.
    Timer.run(() {
      final (:panel, :before) = from;
      if (!mounted || !panel.mounted || panel.question == before) return;
      if (!panel.sendQuestion()) return;
      _awaitAnswer();
      _sayMoment();
    });
  }

  /// The question was started with the headphones, by someone who may not be
  /// looking at the phone.
  bool _askedByButton = false;
  DictationStatus _dictationWas = DictationStatus.idle;

  @override
  bool get recordsUnseen => _askedByButton && PhonePlayer.hearsUnseen;

  /// Whether pressing headphones three times asks a question.
  bool get _canAskByButton =>
      _dictation != null && ref.read(canDictateProvider);

  /// Whether a question is being asked, or its answer is on its way.
  bool get _awaitsAnswer => _answerTimer != null;
  Timer? _answerTimer;
  Timer? _unseenFrames;

  /// The phone stays awake, and works out of view, until the voice has the
  /// answer, or none came for long.
  void _awaitAnswer() {
    _answerTimer?.cancel();
    _answerTimer = Timer(const Duration(minutes: 5), () {
      if (mounted) _answerIsHere();
    });
    _drawUnseen();
    _showPlayer();
  }

  void _answerIsHere() {
    if (_answerTimer == null) return;
    _answerTimer!.cancel();
    _answerTimer = null;
    _momentSoon?.cancel();
    _unseenFrames?.cancel();
    _unseenFrames = null;
    _showPlayer();
  }

  /// Out of view Flutter builds nothing, but it is the panel that asks the
  /// AI and has the answer read. So while one is awaited it is built all the
  /// same, and is there with the answer when the app is back.
  void _drawUnseen() {
    if (!_awaitsAnswer || !_state._hidden || _unseenFrames != null) return;
    _unseenFrames = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (mounted && _state._hidden) {
        WidgetsBinding.instance.scheduleWarmUpFrame();
        return;
      }
      timer.cancel();
      _unseenFrames = null;
    });
  }

  /// What went wrong with a question. One started with the headphones is
  /// also told by the voice.
  void _tellAsker(String message) {
    final voice = _listening;
    if (!mounted || !_askedByButton || voice == null) return;
    if (!voice.isOn || (voice.isGoing && !voice.givesWay)) return;
    unawaited(voice.readAside(this, message));
  }

  /// Whether the book wasn't read on or moved since the last question: the
  /// next one goes on with that conversation.
  bool _asksFurther = false;

  /// Three presses of the headphones, while the voice is paused.
  void _askByButton() {
    final dictation = _dictation;
    if (dictation == null || !ref.read(canDictateProvider)) return;
    if (_asksAloud) return _endQuestion();
    _askedByButton = true;
    _dictationWas = DictationStatus.idle;
    final snacks = Snacks.of(_state._pageAreaKey.currentContext ?? context);
    void refuse(String message) {
      snacks.info(message);
      _tellAsker(message);
    }

    if (_state._hidden && !PhonePlayer.hearsUnseen) {
      return refuse('To ask a question, open the app first.');
    }
    if (_state._panelKey.currentState?.hasDraft ?? false) {
      return refuse('Save the paragraph you are editing first.');
    }
    // An answer paused halfway keeps the book's place from being known.
    unawaited(_listening?.endAside());
    unawaited(_askAloud(byButton: true));
  }

  /// The question is over. What comes before the microphone is on is a press
  /// too many, not an end.
  void _endQuestion() {
    if (_dictation!.status != DictationStatus.recording) return;
    _saysMoment = true;
    _dictation!.finish();
  }

  /// The microphone on the voice's bar: the first tap records a question
  /// about the page, the second has it answered. With [byButton] it was
  /// started with the headphones, maybe with the app out of view.
  Future<void> _askAloud({bool byButton = false}) async {
    final dictation = _dictation!;
    if (_asksAloud) return dictation.finish();
    _askedByButton = byButton;
    _saysMoment = false;
    final snacks = Snacks.of(_state._pageAreaKey.currentContext ?? context);
    void refuse(void Function(String) show, String message) {
      show(message);
      _tellAsker(message);
    }

    if (ref.read(aiServiceProvider) == null) {
      return refuse(snacks.warning, 'Choose a model in Settings first.');
    }
    // What was heard when the reader stopped, also if the page is another
    // one once the question is there.
    const nothing = 'There is nothing translated on this page to ask about.';
    final unseen = _state._hidden;
    final words = _listening?.words;
    var asked = unseen ? null : _askedAbout();
    if (!unseen && asked == null) return refuse(snacks.info, nothing);
    _awaitAnswer();
    final question = await dictate(
      dictation,
      this,
      snacks,
      onFailed: _tellAsker,
    );
    if (question == null || !mounted) return _answerIsHere();
    if (byButton &&
        _asksFurther &&
        (_state._panelKey.currentState?.followUp(question) ?? false)) {
      return _awaitAnswer();
    }
    if (unseen) {
      asked = await _askedUnseen(words);
      if (!mounted) return;
    }
    if (asked == null) {
      _answerIsHere();
      return refuse(snacks.info, nothing);
    }
    _awaitAnswer();
    _asksFurther = true;
    // A panel that is open is about other words.
    if (_state._picked != null) {
      setState(_state._dropPicked);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final (:ranges, :passages, :place, :first, :last) = asked;
    setState(() {
      _state._dropPageSelection();
      // The page marks the words itself.
      _state._held = true;
      _state._pickedRanges = ranges;
      _state._picked = PanelSelection(
        text: ranges.map((range) => range.words).join(' '),
        passages: passages,
        place: place,
        flagged: _state._flaggedOnChapter,
        spoken: (question: question, first: first, last: last),
      );
    });
    _state._setChrome(false);
  }

  /// How many paragraphs before and after the voice stand for the page while
  /// none is shown.
  static const _unseenBefore = 8;
  static const _unseenAfter = 2;

  /// As [_askedAbout], with the app out of view: the page still shows where
  /// the voice was then, so it goes by the paragraphs around [words].
  Future<_AskedAbout?> _askedUnseen(
    ({String chapter, List<SpokenRange> ranges})? words,
  ) async {
    final listed = words == null
        ? null
        : _bookNow?.chapters
              .where((chapter) => chapter.key == words.chapter)
              .firstOrNull;
    if (listed == null) return null;
    final chapter = await _state._textForSearch(listed);
    if (chapter == null) return null;
    final told = [
      for (final (index, block) in chapter.blocks.indexed)
        if (block is ReaderTextBlock && block.ref != null) index,
    ];
    var ranges = [
      for (final range in _rangesIn(chapter, words))
        if (told.contains(range.block)) range,
    ];
    if (ranges.isEmpty) {
      // At a title it is about the paragraph under it.
      final at = words!.ranges.firstOrNull?.block ?? 0;
      final block = told.where((block) => block > at).firstOrNull;
      if (block == null) return null;
      final text = (chapter.blocks[block] as ReaderTextBlock).text.plain;
      ranges = [_HeldRange(chapter.key, block, 0, text.length, text)];
    }
    final first = told.indexOf(ranges.first.block);
    final last = told.indexOf(ranges.last.block);
    return _askedOf(chapter, ranges, [
      for (final block in told.sublist(
        math.max(0, first - _unseenBefore),
        math.min(told.length, last + 1 + _unseenAfter),
      ))
        (chapter.blocks[block] as ReaderTextBlock).ref!,
    ]);
  }

  /// The sentence the voice is at, or that it would start with on a page
  /// turned to by hand, and the first and last paragraph of the page. Null for a
  /// page without a translation.
  _AskedAbout? _askedAbout() {
    final onScreen = _state._pagesOnScreen;
    if (onScreen == null || onScreen.$1.isMissing) return null;
    final (chapter, pages) = onScreen;
    ReaderTextBlock? told(int block) => switch (chapter.blocks[block]) {
      final ReaderTextBlock text when text.ref != null => text,
      _ => null,
    };
    // Chapter titles have nothing to ask about.
    var ranges = [
      for (final range in _rangesIn(chapter, _topWords ?? _listening?.words))
        if (told(range.block) != null) range,
    ];
    final slices = [
      for (final page in pages)
        for (final item in page.items)
          if (item is TextSlice && told(item.block) != null) item,
    ];
    if (slices.isEmpty) return null;
    if (ranges.isEmpty) {
      final top = slices.first;
      final text = told(top.block)!.text.plain;
      final sentence = splitSentences(
        text,
      ).where((sentence) => top.start < sentence.end).firstOrNull;
      final (start, end) = sentence == null
          ? (top.start, top.end)
          : (sentence.start, sentence.end);
      ranges = [
        _HeldRange(
          chapter.key,
          top.block,
          start,
          end,
          text.substring(start, end),
        ),
      ];
    }
    return _askedOf(chapter, ranges, [
      for (final slice in slices) told(slice.block)!.ref!,
    ]);
  }

  /// [ranges] of [chapter] on a page with the paragraphs [page].
  static _AskedAbout _askedOf(
    ReaderChapter chapter,
    List<_HeldRange> ranges,
    List<ParagraphRef> page,
  ) {
    ParagraphRef refOf(_HeldRange range) =>
        (chapter.blocks[range.block] as ReaderTextBlock).ref!;
    final index = refOf(ranges.first).chapterIndex;
    ranges = [
      for (final range in ranges)
        if (refOf(range).chapterIndex == index) range,
    ];
    final numbers = [
      for (final ref in page)
        if (ref.chapterIndex == index) ref.number,
      for (final range in ranges) refOf(range).number,
    ];
    return (
      ranges: ranges,
      passages: [
        for (final range in ranges) SelectedPassage(refOf(range), range.words),
      ],
      place: _ReaderViewState._placeOf(chapter, ranges),
      first: numbers.reduce(math.min),
      last: numbers.reduce(math.max),
    );
  }

  /// The book as the voice knows it. Out of view nothing is built, so what
  /// is loaded or translated meanwhile isn't in the reader's own.
  ReaderBook? get _bookNow => !mounted
      ? null
      : _state._hidden
      ? _newest ?? _state._book
      : _state._book;
  ReaderBook? _newest;

  Future<void> _renewBook() async {
    if (!mounted || !_state._hidden) return;
    try {
      final stored = await ref.read(readerBookProvider(widget.bookId).future);
      if (mounted && _state._hidden) _newest = stored;
    } catch (e) {
      AppLogger().w('Could not look at the book again', error: e);
    }
  }

  Future<bool> _waitForNext(ReaderChapter? next) async {
    if (!mounted) return false;
    // The voice is made ahead of what is heard, so a short chapter may end
    // before its first words have asked for this.
    if (_state._hidden) {
      final chapters = _bookNow?.chapters ?? const [];
      final at = next == null ? chapters.length : chapters.indexOf(next);
      if (at > 0) await _readOnUnseen(chapters[at - 1].key);
      if (!mounted) return false;
    }
    if (!ref
        .read(nextChaptersProvider.notifier)
        .isComing(widget.bookId, next?.missing.firstOrNull?.chapterIndex)) {
      return false;
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    return mounted;
  }

  /// The chapter whose next one was looked for with the app out of view.
  String? _readOnAfter;

  /// Out of view the voice gets the next chapter ready as the page does in
  /// view, for those who chose that. The phone's player hears of a chapter
  /// that came in either way.
  Future<void> _readOnUnseen(String chapter) async {
    if (_readOnAfter == chapter) return;
    _readOnAfter = chapter;
    await _renewBook();
    if (!mounted || !_state._hidden) return;
    _showPlayer();
    if (!ref.read(readsOnProvider)) return;
    final book = _bookNow;
    final at = book?.indexOfKey(chapter) ?? -1;
    if (at >= 0) _state._getReady(book!.chapters.elementAtOrNull(at + 1));
  }

  /// Where the page shown starts.
  ListeningPlace? _topOfPage() {
    final onScreen = _state._pagesOnScreen;
    if (onScreen == null || onScreen.$1.isMissing) return null;
    final (block, offset) = onScreen.$2.first.anchor;
    return (chapter: onScreen.$1.key, block: block, offset: offset);
  }

  /// Where the selected words start.
  ListeningPlace? _selectionStart() {
    final page = _state._selectedPage;
    final chapter = _state._span?.text;
    final range = _state._pageContents[page]?.selectedRanges().firstOrNull;
    if (page == null || chapter == null || range == null) return null;
    final (index, a, b) = range;
    final item = page.items[index];
    if (item is! TextSlice) return null;
    return (
      chapter: chapter.key,
      block: item.block,
      offset: item.start + math.min(a, b),
    );
  }

  void _voiceChanged() {
    if (!mounted) return;
    final voice = _listening!;
    final was = _voiceWas;
    _voiceWas = voice.status;
    final wasAside = _voiceWasAside;
    _voiceWasAside = voice.aside != null;
    // Saying that the answer takes a moment isn't the answer.
    final goes = voice.isGoing && !voice.givesWay;
    if (goes || !voice.isOn) {
      _answerIsHere();
      if (voice.aside == null) _asksFurther = false;
    }
    // Going on with the book, or turning the voice off, drops the question.
    if (_asksAloud && (goes || !voice.isOn)) _dictation!.cancel();
    if ((_edits?.isOpen ?? false) && (goes || !voice.isOn)) _edits!.giveUp();
    if (_hidesBars && voice.status == ListeningStatus.playing) {
      _hidesBars = false;
      _state._setChrome(false);
    }
    if (!voice.isOn) {
      _follows = false;
      _hidesBars = false;
      // The sheet says it itself while it is open.
      if (voice.message case final message?
          when was != ListeningStatus.off && _state._onTop) {
        final snacks = Snacks.of(_state._pageAreaKey.currentContext ?? context);
        voice.failed ? snacks.error(message) : snacks.info(message);
      }
    }
    // The book only waits, so nothing else tells that an answer couldn't be
    // read.
    if (voice.isOn && wasAside && voice.aside == null && voice.failed) {
      final message = voice.message;
      if (message != null && _state._onTop) {
        Snacks.of(_state._pageAreaKey.currentContext ?? context).error(message);
      }
    }
    _showPlayer();
    _keepUnseen();
    setState(() {});
  }

  /// Whether the voice was reading an answer of the AI.
  bool _voiceWasAside = false;

  /// The panel with the answers goes, and the voice goes on with the book.
  void _endAnswer() {
    // It tells the page, which may be in the middle of changing.
    if (_edits case final edits?) unawaited(Future.microtask(edits.giveUp));
    if (_listening case final voice?
        when voice.aside != null && !voice.givesWay) {
      unawaited(Future.microtask(voice.endAside));
    }
  }

  /// Shows the book in Android's player. A sample of a voice isn't one.
  void _showPlayer() {
    if (!PhonePlayer.supported) return;
    final voice = _listening;
    final book = _bookNow;
    final chapter = voice?.chapter;
    final at = chapter == null ? -1 : book?.indexOfKey(chapter) ?? -1;
    if (voice == null || !voice.isOn || at < 0) {
      _player.hide();
      _hasCover = false;
      return;
    }
    final title = book!.chapters[at].title;
    _player.show((
      title: title.isEmpty ? book.title : title,
      book: book.title,
      // The buttons are those of a pause while an answer is awaited.
      playing: voice.isGoing && !voice.givesWay,
      nextChapter: voice.hasNextChapter,
      progress: voice.progress,
      moving: voice.status == ListeningStatus.playing && !voice.givesWay,
      asks: _canAskByButton,
      asking:
          _awaitsAnswer ||
          (_edits?.isOpen ?? false) ||
          !(_dictation?.isIdle ?? true),
    ));
    if (!_hasCover) {
      _hasCover = true;
      unawaited(_showCover());
    }
  }

  Future<void> _showCover() async {
    final store = ref.read(bookImageStoreProvider);
    try {
      final book = await store.db.booksDao.getBook(widget.bookId);
      final cover = book == null ? null : await store.coverOf(book);
      final picture =
          cover?.picture.bytes ??
          (book == null ? null : await siteCoverOf(book));
      if (mounted) _player.setCover(picture);
    } catch (e) {
      AppLogger().w('The player has no cover', error: e);
      if (mounted) _player.setCover(null);
    }
  }

  void _playerPressed(PhonePlayerButton button) {
    final voice = _listening;
    if (!mounted || voice == null || !voice.isOn) {
      _player.hide();
      return;
    }
    if (_edits case final edits? when edits.isOpen) {
      switch (button) {
        case PhonePlayerButton.play:
          return edits.press(const EditAnswer.approve());
        case PhonePlayerButton.previous:
        case PhonePlayerButton.next:
          return edits.press(const EditAnswer.reject());
        case PhonePlayerButton.asked:
          return edits.endRecording();
        // Android wants quiet, as for a call.
        case PhonePlayerButton.pause:
          return edits.giveUp();
        case PhonePlayerButton.ask:
        case PhonePlayerButton.stop:
        case PhonePlayerButton.previousChapter:
        case PhonePlayerButton.nextChapter:
          edits.giveUp();
      }
    }
    if (!(_dictation?.isIdle ?? true)) {
      switch (button) {
        case PhonePlayerButton.play:
        case PhonePlayerButton.pause:
        case PhonePlayerButton.ask:
        case PhonePlayerButton.asked:
          return _asksAloud ? _endQuestion() : _endField();
        case PhonePlayerButton.previous:
        case PhonePlayerButton.next:
          return _dictation!.cancel();
        case PhonePlayerButton.stop:
        case PhonePlayerButton.previousChapter:
        case PhonePlayerButton.nextChapter:
      }
    }
    switch (button) {
      case PhonePlayerButton.ask:
        if (!voice.isGoing || voice.givesWay) _askByButton();
      case PhonePlayerButton.asked:
        break;
      case PhonePlayerButton.play:
        if (voice.aside == EditsAloud.said && !_awaitsAnswer) {
          // "Changed." needn't be heard out.
          unawaited(voice.endAside());
        }
        if (!voice.isGoing) _toggleVoice();
      case PhonePlayerButton.pause:
        if (voice.isGoing) voice.pause();
      case PhonePlayerButton.stop:
        unawaited(voice.stop());
      case PhonePlayerButton.previous:
        _moveVoice(voice.previous);
      case PhonePlayerButton.next:
        _moveVoice(voice.next);
      case PhonePlayerButton.previousChapter:
        _moveVoice(voice.previousChapter);
      case PhonePlayerButton.nextChapter:
        _moveVoice(voice.nextChapter);
    }
  }

  void _playerDragged(Duration at) {
    final voice = _listening;
    if (mounted && voice != null && voice.isOn) {
      _moveVoice(() => voice.seek(at));
    }
  }

  /// Whether the reader is doing something with the page, or it is moving.
  bool get _isPageBusy {
    final reader = _state;
    final controller = reader._controller;
    return reader._target != null ||
        controller == null ||
        !controller.hasClients ||
        reader._fingers > 0 ||
        reader._scrub != null ||
        reader._searching ||
        reader._selected != null ||
        reader._picked != null ||
        controller.position.isScrollingNotifier.value;
  }

  /// The item of the page view that has the words the voice is at, or null
  /// while that chapter isn't laid out.
  int? get _voicePage {
    final reader = _state;
    final place = _listening?.place;
    final chapter = place == null
        ? -1
        : reader._book?.indexOfKey(place.chapter);
    final span = reader._window
        .where((span) => span.chapter == chapter)
        .firstOrNull;
    final pages = span?.pages;
    if (place == null || span == null || pages == null) return null;
    return span.start +
        _ReaderViewState._pageOf(pages, place.block, place.offset) ~/
            reader._per;
  }

  /// Whether the voice is on the page shown, or about to come to it: the
  /// sentence it is reading ends there.
  bool get _voiceIsHere {
    final goal = _voicePage;
    final controller = _state._controller;
    if (goal == null || controller == null || !controller.hasClients) {
      return false;
    }
    final now = controller.page?.round();
    if (now == null) return false;
    if (goal >= now) return goal == now;
    final words = _listening?.words;
    final onScreen = _state._pagesOnScreen;
    return words != null &&
        onScreen != null &&
        onScreen.$1.key == words.chapter &&
        words.ranges.any(
          (range) => onScreen.$2.any(
            (page) => page.contains(range.block, range.end - 1),
          ),
        );
  }

  /// Turns to the page the voice has come to. While the reader does
  /// something with the page it waits.
  void _followVoice() {
    final reader = _state;
    final place = _listening?.place;
    final book = reader._book;
    if (!mounted || place == null || book == null) return;
    if (reader._hidden) return;
    if (_isPageBusy) {
      // While it speaks it calls again soon enough.
      if (_follows && !_listening!.isGoing) {
        _followsSoon?.cancel();
        _followsSoon = Timer(const Duration(milliseconds: 200), _followVoice);
      }
      return;
    }
    final controller = reader._controller!;

    final chapter = book.indexOfKey(place.chapter);
    if (chapter < 0) return;
    final goal = _voicePage;
    if (goal == null) {
      if (_follows) {
        _openChapter(
          chapter,
          _Anchor(place.block, place.offset),
          byVoice: true,
        );
      }
      return;
    }
    final now = controller.page!.round();
    if (goal == now) {
      // Back on its page, by hand or because the voice caught up.
      if (!_follows) setState(_stayWithVoice);
      return;
    }
    // Turned a moment early, the page waits for the voice.
    if (!_follows || _voiceIsHere) return;
    _voiceGoal = goal;
    if ((goal - now).abs() == 1) {
      controller.animateToPage(
        goal,
        duration: pageTurnDuration,
        curve: pageTurnCurve,
      );
    } else {
      controller.jumpToPage(goal);
    }
  }

  /// Whether the reader has turned away from the page being read aloud.
  bool get _awayFromVoice =>
      !_follows &&
      (_listening?.isOn ?? false) &&
      _listening?.place != null &&
      !_voiceIsHere;

  void _backToVoice() {
    setState(_stayWithVoice);
    _followVoice();
  }

  /// Whether the voice is on a page before the one shown.
  bool get _voiceIsBefore {
    final reader = _state;
    if (_voicePage case final page?) {
      return page < (reader._controller?.page?.round() ?? 0);
    }
    final chapter = reader._book?.indexOfKey(_listening!.place!.chapter) ?? 0;
    return chapter < reader._chapter;
  }

  /// Moves the voice from where it is, also when the reader has turned to
  /// another page, and takes the page there.
  void _moveVoice(VoidCallback move) {
    _asksFurther = false;
    _stayWithVoice();
    move();
  }

  /// The words the play button starts with when the reader has turned away
  /// from the voice: those at the top of the page shown.
  ({String chapter, List<SpokenRange> ranges})? get _topWords {
    if (!_awayFromVoice || _listening!.isGoing) return null;
    final top = _topOfPage();
    final chapter = _state._pagesOnScreen?.$1;
    if (top == null || chapter == null) return null;
    final text = ListeningText.of(chapter);
    final start = text.sentenceFrom(top.block, top.offset);
    if (start >= text.text.length) return null;
    return (
      chapter: chapter.key,
      ranges: text.rangesOf(start, text.endOf(start)),
    );
  }

  /// The words of [chapter] being read aloud, or to be read next, for its
  /// pages to mark. They stay marked where the voice was paused while the
  /// reader looks at other pages.
  List<_HeldRange> _spokenRanges(ReaderChapter chapter) =>
      _rangesIn(chapter, _listening?.words);

  static List<_HeldRange> _rangesIn(
    ReaderChapter chapter,
    ({String chapter, List<SpokenRange> ranges})? words,
  ) {
    if (words == null || words.chapter != chapter.key) return const [];
    return [
      for (final (:block, :start, :end) in words.ranges)
        // After an edit the place may hold other words, or none.
        if (chapter.blocks.elementAtOrNull(block) case ReaderTextBlock(
          :final text,
        ) when end <= text.plain.length)
          _HeldRange(
            chapter.key,
            block,
            start,
            end,
            text.plain.substring(start, end),
          ),
    ];
  }

  /// Whether the voice's bar is over the page.
  bool get _hasVoiceBar =>
      (_listening?.isOn ?? false) &&
      !_state._locked &&
      !_state._searching &&
      _state._picked == null;

  Widget _voiceBar(ReaderColors colors) {
    final voice = _listening!;
    return ListeningBar(
      listening: voice,
      colors: colors,
      onToggle: _toggleVoice,
      onPrevious: () => _moveVoice(voice.previous),
      onNext: () => _moveVoice(voice.next),
      onSettings: () => unawaited(_showListening()),
      wayBack: _awayFromVoice
          ? (isBefore: _voiceIsBefore, onPressed: _backToVoice)
          : null,
      microphone: ref.watch(canDictateProvider) ? _microphone(colors) : null,
    );
  }

  Widget _microphone(ReaderColors colors) {
    final dictation = _dictation!;
    final status = _asksAloud ? dictation.status : DictationStatus.idle;
    return IconButton(
      key: const Key('listening-ask'),
      tooltip: switch (status) {
        DictationStatus.idle => 'Ask about this page aloud',
        DictationStatus.starting ||
        DictationStatus.writing => dictationTooltip(status),
        _ => 'Ask',
      },
      onPressed: status == DictationStatus.writing
          ? null
          : () => unawaited(_askAloud()),
      icon: DictationIcon(
        status: status,
        level: dictation.level,
        color: colors.muted,
      ),
    );
  }

  /// What is said over the voice's bar, if anything.
  Widget? _voiceChip(ReaderColors colors) => _asksAloud
      ? DictationChip(dictation: _dictation!, colors: colors)
      : _listening!.isLoading
      ? ShownLate(
          child: ListeningChip(colors: colors, text: 'Loading the voice…'),
        )
      : null;

  /// The app went out of view. iOS stops it there, and the voice would break
  /// off mid-word; on Android the player keeps it going.
  void _listeningHidden() {
    _drawUnseen();
    if (defaultTargetPlatform == TargetPlatform.iOS) _listening?.pause();
    _keepUnseen();
  }

  /// While the app is out of view its pages stand still, so the reader's
  /// place is kept from the voice: Android may end the app before it is
  /// opened again.
  void _keepUnseen() {
    final voice = _listening;
    final place = voice?.place;
    if (!_state._hidden || place == null) return;
    if (voice!.isGoing) unawaited(_readOnUnseen(place.chapter));
    if (!_follows) return;
    _heardUnseen = place;
    unawaited(
      _state._places.reached(widget.bookId, place.chapter, atEnd: false),
    );
    ref
        .read(readerPositionProvider(widget.bookId).notifier)
        .save(ReaderPosition(place.chapter, place.block, place.offset));
    if (!voice.isGoing) unawaited(_state._places.flush(widget.bookId));
  }

  /// The app is back in view: the page goes to where the voice is, or where
  /// it stopped meanwhile.
  void _listeningShown() {
    final heard = _heardUnseen;
    _heardUnseen = null;
    _readOnAfter = null;
    final reader = _state;
    // The voice may be in a chapter that came in meanwhile.
    if (_newest case final book? when mounted) {
      _newest = null;
      setState(() => reader._takeBook(book));
    }
    if (!mounted || heard == null) return;
    // What the reader was doing there wins.
    if (reader._searching || reader._picked != null) return;
    final place = _listening?.place ?? heard;
    final chapter = reader._book?.indexOfKey(place.chapter) ?? -1;
    if (chapter < 0) return;
    _openChapter(chapter, _Anchor(place.block, place.offset), byVoice: true);
  }

  void _endListening() {
    _followsSoon?.cancel();
    _answerTimer?.cancel();
    _answerTimer = null;
    _momentSoon?.cancel();
    _unseenFrames?.cancel();
    if (_dictation case final dictation?) {
      dictation.removeListener(_dictationChanged);
      // Buttons that listen to it can't be told while the tree is taken down.
      unawaited(Future.microtask(() => dictation.cancelFor(this)));
      _dictation = null;
    }
    _player.hide();
    _edits?.dispose();
    _edits = null;
    _listening?.removeListener(_voiceChanged);
    _listening?.dispose();
    _listening = null;
  }
}
