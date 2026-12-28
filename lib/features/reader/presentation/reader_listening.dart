part of 'reader_view.dart';

/// How long a page turned by hand has to lie still before the voice goes on
/// from it. Leafing through several, it doesn't start on each.
const _voiceFollowsAfter = Duration(milliseconds: 600);

/// Reading the book aloud: the words being read are marked, the pages turn
/// with the voice, and the voice goes along to a page turned to by hand.
mixin _Listening on ConsumerState<ReaderView> {
  /// The voice, made when it is first asked for.
  BookListening? _listening;
  ListeningStatus _voiceWas = ListeningStatus.off;

  /// Whether the pages turn with the voice. Not while the reader has turned
  /// to another one and the voice hasn't come along.
  bool _follows = false;

  /// Runs from a turn by hand until the voice comes along.
  Timer? _comingAlong;

  /// The item of the page view the voice is turning to.
  int? _voiceGoal;

  /// Where the voice has come to while the app is out of view.
  ListeningPlace? _heardUnseen;

  /// Whether the bars go once the voice starts, as they do after the button
  /// in them, but not while its own buttons are being used.
  bool _hidesBars = false;

  /// Whether books are translated to English.
  bool _english = false;

  /// How the series' names are said, once the voice or its sheet needs them;
  /// null in it for a book without a series.
  Future<WordLearning?>? _names;

  /// Android's player for the voice, and whether it has the book's cover.
  late final _player = PhonePlayer(
    onPressed: _playerPressed,
    onSeek: _playerDragged,
  );
  bool _hasCover = false;

  /// The chapters whose words were looked at, each once while the reader is
  /// open, and what the user said when asked about them.
  final _wordsSeen = <String>{};
  bool? _asksAi;

  _ReaderViewState get _state => this as _ReaderViewState;

  void _openChapter(int index, _Target target, {bool byVoice = false});

  /// The voices only read English, and a book read as is isn't in it.
  bool _canListen(ReaderBook book) =>
      listeningInBuild && !book.original && _english;

  /// Reads aloud from [from], or else from the top of the page shown. When
  /// the voice still has to be downloaded, or the service that makes it needs
  /// a key, it opens the sheet for that first.
  Future<void> _listen({ListeningPlace? from}) async {
    final ready = await _voiceIsReady();
    if (!mounted) return;
    if (!ready) return _showListening(from: from);
    final place = from ?? _topOfPage();
    if (place == null) return;
    _stayWithVoice();
    _hidesBars = true;
    await _voice.start(place, page: from == null);
  }

  void _stayWithVoice() {
    _comingAlong?.cancel();
    _comingAlong = null;
    _follows = true;
  }

  /// The reader turned to another page. Once it lies still the voice goes on
  /// from its top.
  void _turnedByHand() {
    _follows = false;
    _comingAlong?.cancel();
    _comingAlong = _listening?.isOn ?? false
        ? Timer(_voiceFollowsAfter, _bringVoice)
        : null;
  }

  void _bringVoice() {
    _comingAlong = null;
    final voice = _listening;
    if (!mounted || voice == null || !voice.isOn) return;
    if (_isPageBusy || !_state._onTop) {
      _comingAlong = Timer(_voiceFollowsAfter, _bringVoice);
      return;
    }
    if (_voiceIsHere) {
      setState(() => _follows = true);
      return;
    }
    // Paused, it goes there when it is let go on. A page without a
    // translation it can't read, and a sample of a voice isn't the book.
    final top = _topOfPage();
    final readsBook =
        voice.status == ListeningStatus.preparing || voice.place != null;
    if (voice.status == ListeningStatus.paused || top == null || !readsBook) {
      setState(() {});
      return;
    }
    _follows = true;
    unawaited(voice.start(top, page: true));
  }

  /// Pauses, or goes on: from the top of the page shown when the reader has
  /// turned to another one meanwhile.
  void _toggleVoice() {
    final voice = _listening!;
    if (voice.status == ListeningStatus.paused && !_follows && !_voiceIsHere) {
      if (_topOfPage() case final top?) {
        _stayWithVoice();
        unawaited(voice.start(top, page: true));
        return;
      }
    }
    if (voice.status == ListeningStatus.paused) _stayWithVoice();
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
    if (ref.read(voiceFilesProvider).isReady) return true;
    return (await ref.read(voiceFilesProvider.notifier).look()).isReady;
  }

  Future<void> _showListening({ListeningPlace? from}) async {
    final start = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.75,
        child: ListeningSheet(listening: _voice, names: _namesHere()),
      ),
    );
    if (start != true || !mounted) return;
    if (from == null && _voice.status == ListeningStatus.paused) {
      _toggleVoice();
    } else {
      await _listen(from: from);
    }
  }

  BookListening get _voice => _listening ??= BookListening(
    output: ref.read(speechOutputProvider)(),
    book: () => mounted ? _state._book : null,
    load: _state._textForSearch,
    settings: () => ref.read(listeningSettingsProvider),
    onMoved: _followVoice,
    learn: _learnWords,
  )..addListener(_voiceChanged);

  Future<WordLearning?> _namesHere() => _names ??= WordLearning.ofBook(
    ref.read(databaseProvider),
    widget.bookId,
    _voice.output.readings,
  );

  /// How long the voice waits at the start for names that are asked for
  /// without a question. What comes later is right from then on.
  static const _waitsForNames = Duration(seconds: 20);

  /// Has the AI say how the unknown words of a chapter are said: after
  /// asking the user when the voice starts there, or by itself when they
  /// chose that. Nothing here keeps the voice from reading.
  Future<void> _learnWords(ListeningText text, {required bool first}) async {
    try {
      final names = await _namesHere();
      final asks = ref.read(listeningSettingsProvider).asksAi ?? _asksAi;
      if (!mounted || names == null || asks == false) return;
      // Of a chapter after this one nothing is asked before the user agreed.
      if (asks == null && !first) return;
      // Nor while nobody sees the question, as when a chapter is chosen on
      // the lock screen.
      final view = WidgetsBinding.instance.lifecycleState;
      if (asks == null && view != null && view != AppLifecycleState.resumed) {
        return;
      }
      final ai = ref.read(aiServiceProvider);
      final chapter = '${text.chapter} ${text.isComplete}';
      if (ai == null || !_wordsSeen.add(chapter)) return;
      final words = names.missing(await _voice.output.unknownWords(text.text));
      if (!mounted || words.isEmpty) return;
      final model = readingModelFor(ai);
      if (asks == null) {
        final agreed = await showUnknownWords(
          context,
          words: words,
          learn: () => names.learn(words, model),
          onAlways: () =>
              ref.read(listeningSettingsProvider.notifier).askAi(true),
        );
        _asksAi = agreed;
        // The setting can still be changed to ask by itself.
        if (!agreed) _wordsSeen.remove(chapter);
        return;
      }
      final learning = names.learn(words, model);
      await (first
          ? learning.timeout(_waitsForNames, onTimeout: () {})
          : learning);
    } catch (e) {
      AppLogger().w('Could not learn how names are said', error: e);
    }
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
    if (_hidesBars && voice.status == ListeningStatus.playing) {
      _hidesBars = false;
      _state._setChrome(false);
    }
    if (!voice.isOn) {
      _comingAlong?.cancel();
      _comingAlong = null;
      _follows = false;
      _hidesBars = false;
      // The sheet says it itself while it is open.
      if (voice.message case final message?
          when was != ListeningStatus.off && _state._onTop) {
        final snacks = Snacks.of(_state._pageAreaKey.currentContext ?? context);
        voice.failed ? snacks.error(message) : snacks.info(message);
      }
    }
    _showPlayer();
    _keepUnseen();
    setState(() {});
  }

  /// Shows the book in Android's player. A sample of a voice isn't one.
  void _showPlayer() {
    if (!PhonePlayer.supported) return;
    final voice = _listening;
    final book = _state._book;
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
      playing: voice.isGoing,
      nextChapter: voice.hasNextChapter,
      progress: voice.progress,
      moving: voice.status == ListeningStatus.playing,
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
    switch (button) {
      case PhonePlayerButton.play:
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
    final now = controller.page!.round();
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
    if (reader._hidden || _isPageBusy) return;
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

  /// Whether the reader has turned away from the page being read aloud, and
  /// the voice isn't coming along: it is paused, or can't read this page.
  bool get _awayFromVoice =>
      !_follows &&
      _comingAlong == null &&
      (_listening?.isOn ?? false) &&
      _listening?.place != null;

  void _backToVoice() {
    setState(_stayWithVoice);
    _followVoice();
  }

  /// The buttons for the sentence before and after go by where the voice is,
  /// and take the page there.
  void _moveVoice(VoidCallback move) {
    _stayWithVoice();
    move();
  }

  /// The words of [chapter] being read aloud, for its pages to mark.
  List<_HeldRange> _spokenRanges(ReaderChapter chapter) {
    final words = _listening?.words;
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

  Widget? _listeningBar(ReaderColors colors) {
    final voice = _listening;
    if (voice == null || !voice.isOn) return null;
    return ListeningBar(
      listening: voice,
      colors: colors,
      onToggle: _toggleVoice,
      onPrevious: () => _moveVoice(voice.previous),
      onNext: () => _moveVoice(voice.next),
      onSettings: () => unawaited(_showListening()),
      onBackToVoice: _awayFromVoice ? _backToVoice : null,
    );
  }

  /// The app went out of view. iOS stops it there, and the voice would break
  /// off mid-word; on Android the player keeps it going.
  void _listeningHidden() {
    if (defaultTargetPlatform == TargetPlatform.iOS) _listening?.pause();
    // The page turned to last has no time left to lie still.
    if (_comingAlong != null) _stayWithVoice();
    _keepUnseen();
  }

  /// While the app is out of view its pages stand still, so the reader's
  /// place is kept from the voice: Android may end the app before it is
  /// opened again.
  void _keepUnseen() {
    final voice = _listening;
    final place = voice?.place;
    if (!_state._hidden || !_follows || place == null) return;
    _heardUnseen = place;
    unawaited(
      _state._places.reached(widget.bookId, place.chapter, atEnd: false),
    );
    ref
        .read(readerPositionProvider(widget.bookId).notifier)
        .save(ReaderPosition(place.chapter, place.block, place.offset));
    if (!voice!.isGoing) unawaited(_state._places.flush(widget.bookId));
  }

  /// The app is back in view: the page goes to where the voice is, or where
  /// it stopped meanwhile.
  void _listeningShown() {
    final heard = _heardUnseen;
    _heardUnseen = null;
    final reader = _state;
    if (!mounted || heard == null) return;
    // What the reader was doing there wins.
    if (reader._searching || reader._picked != null) return;
    final place = _listening?.place ?? heard;
    final chapter = reader._book?.indexOfKey(place.chapter) ?? -1;
    if (chapter < 0) return;
    _openChapter(chapter, _Anchor(place.block, place.offset), byVoice: true);
  }

  void _endListening() {
    _comingAlong?.cancel();
    _player.hide();
    _listening?.removeListener(_voiceChanged);
    _listening?.dispose();
    _listening = null;
    unawaited(_names?.then((names) => names?.dispose()));
  }
}

/// Over the page while the voice is on another one.
class _BackToVoice extends StatelessWidget {
  const _BackToVoice({required this.colors, required this.onTap});

  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: colors.bar,
    elevation: 2,
    shape: StadiumBorder(
      side: BorderSide(color: colors.muted.withValues(alpha: 0.35)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.headphones, size: 18, color: colors.muted),
            const SizedBox(width: 8),
            Text('Back to the voice', style: TextStyle(color: colors.text)),
          ],
        ),
      ),
    ),
  );
}
