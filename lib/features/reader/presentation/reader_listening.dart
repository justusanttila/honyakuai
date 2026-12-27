part of 'reader_view.dart';

/// Reading the book aloud: the words being read are marked, and the pages
/// follow the voice until the reader turns one by hand.
mixin _Listening on ConsumerState<ReaderView> {
  /// The voice, made when it is first asked for.
  BookListening? _listening;
  ListeningStatus _voiceWas = ListeningStatus.off;

  /// Whether the pages turn with the voice.
  bool _follows = false;

  /// The item of the page view the voice is turning to.
  int? _voiceGoal;

  /// Whether the bars go once the voice starts, as they do after the button
  /// in them, but not while its own buttons are being used.
  bool _hidesBars = false;

  /// Whether books are translated to English.
  bool _english = false;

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
    _follows = true;
    _hidesBars = true;
    await _voice.start(place, page: from == null);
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
        child: ListeningSheet(listening: _voice),
      ),
    );
    if (start == true && mounted) await _listen(from: from);
  }

  BookListening get _voice => _listening ??= BookListening(
    output: ref.read(speechOutputProvider)(),
    book: () => mounted ? _state._book : null,
    load: _state._textForSearch,
    settings: () => ref.read(listeningSettingsProvider),
    onMoved: _followVoice,
  )..addListener(_voiceChanged);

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
      _follows = false;
      _hidesBars = false;
      // The sheet says it itself while it is open.
      if (voice.message case final message?
          when was != ListeningStatus.off && _state._onTop) {
        final snacks = Snacks.of(_state._pageAreaKey.currentContext ?? context);
        voice.failed ? snacks.error(message) : snacks.info(message);
      }
    }
    setState(() {});
  }

  /// Turns to the page the voice has come to. While the reader does
  /// something with the page it waits.
  void _followVoice() {
    final reader = _state;
    final place = _listening?.place;
    final book = reader._book;
    final controller = reader._controller;
    if (!mounted || place == null || book == null) return;
    if (reader._target != null || controller == null) return;
    if (!controller.hasClients || reader._fingers > 0) return;
    if (reader._scrub != null || reader._searching) return;
    if (reader._selected != null || reader._picked != null) return;
    if (controller.position.isScrollingNotifier.value) return;

    final chapter = book.indexOfKey(place.chapter);
    if (chapter < 0) return;
    final span = reader._window
        .where((span) => span.chapter == chapter)
        .firstOrNull;
    final pages = span?.pages;
    if (span == null || pages == null) {
      if (_follows) {
        _openChapter(
          chapter,
          _Anchor(place.block, place.offset),
          byVoice: true,
        );
      }
      return;
    }
    final goal =
        span.start +
        _ReaderViewState._pageOf(pages, place.block, place.offset) ~/
            reader._per;
    final now = controller.page!.round();
    if (goal == now) {
      // Back on its page, by hand or because the voice caught up.
      if (!_follows) setState(() => _follows = true);
      return;
    }
    if (!_follows) return;
    _voiceGoal = goal;
    if ((goal - now).abs() == 1) {
      controller.animateToPage(
        goal,
        duration: _pageTurnDuration,
        curve: _pageTurnCurve,
      );
    } else {
      controller.jumpToPage(goal);
    }
  }

  /// Whether the reader has turned away from the page being read aloud.
  bool get _awayFromVoice =>
      !_follows && (_listening?.isOn ?? false) && _listening?.place != null;

  void _backToVoice() {
    setState(() => _follows = true);
    _followVoice();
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
      onSettings: () => unawaited(_showListening()),
      onBackToVoice: _awayFromVoice ? _backToVoice : null,
    );
  }

  /// The app went out of view. iOS stops it there, and Android too unless it
  /// may work in the background: the voice would break off mid-word.
  void _listeningHidden() {
    final goesOn = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => false,
      TargetPlatform.android => BackgroundWork.instance.enabled,
      _ => true,
    };
    if (!goesOn) _listening?.pause();
  }

  void _endListening() {
    _listening?.removeListener(_voiceChanged);
    _listening?.dispose();
    _listening = null;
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
