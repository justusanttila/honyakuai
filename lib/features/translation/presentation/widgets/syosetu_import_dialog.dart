import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/utils/platform_files.dart';
import '../../../../services/app_logger.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../../books/presentation/book_titles_jobs.dart';
import '../../../books/presentation/library_layout.dart';
import '../../../input/domain/syosetu/syosetu_importer.dart';
export '../../../input/domain/syosetu/syosetu_importer.dart'
    show syosetuNovelOfFile;
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../../domain/services/book_chapter_appender.dart';
import '../providers/web_novel_imports.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../translation_file/domain/translation_file.dart';
import 'book_file_import.dart';
import 'find_novel_icon.dart';
import 'novel_search_page.dart';
import '../providers/novel_search.dart';

/// Folder holding downloaded episodes and the combined input files.
Future<Directory> syosetuImportDirectory() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'HonyakuAI', 'syosetu'));
  await dir.create(recursive: true);
  return dir;
}

/// How many episodes a sample import takes, and how many "load more" adds.
const defaultSyosetuEpisodeBatch = 10;

/// The import screen: a web novel from its link (downloaded in the
/// background) or a book file, each with its own settings.
/// With [droppedFile] (a file dropped on the window) it opens on Book file
/// with that file chosen.
Future<void> showImportDialog(BuildContext context, {String? droppedFile}) {
  if (droppedFile == null) return showSyosetuImportDialog(context);
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SyosetuImportDialog(droppedFile: droppedFile),
  );
}

/// Asks for a Syosetu or Kakuyomu link (or a saved page), downloads the first episodes
/// (or all of them) and adds the result to the open project as a book.
/// With [initialInput] (a novel imported before) it loads more episodes
/// into that book; otherwise a book file can be chosen instead.
/// [bookTitle] names the book that loads more, for the progress shown
/// once the dialog is hidden. [englishTitle] is the title a new book gets
/// when the library chat has one for it.
Future<void> showSyosetuImportDialog(
  BuildContext context, {
  String? initialInput,
  String? link,
  String? bookTitle,
  String? englishTitle,
  VoidCallback? onStarted,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SyosetuImportDialog(
      initialInput: initialInput,
      link: link,
      bookTitle: bookTitle,
      englishTitle: englishTitle,
      onStarted: onStarted,
    ),
  );
}

/// Opens the dialog of an import again, after it was hidden, to see its
/// progress or what it did.
Future<void> showWebNovelImport(BuildContext context, WebNovelImport job) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SyosetuImportDialog(
      jobId: job.id,
      initialInput: job.loadsMore ? job.label : null,
      link: job.loadsMore ? null : job.label,
      bookTitle: job.name,
    ),
  );
}

/// Opens the novel search. Its Import buttons open the Import screen over
/// the chat, so the import runs while the chat stays open.
/// A split library ([LibrarySplit]) shows it on its right side instead.
Future<void> findAndImportNovel(BuildContext context) async {
  final navigator = Navigator.of(context);
  if (LibrarySplit.on(navigator)) {
    navigator.popUntil((route) => route.isFirst);
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(libraryPaneProvider.notifier).state = const FindNovelPane();
    return;
  }
  await showNovelSearch(context);
}

class SyosetuImportDialog extends ConsumerStatefulWidget {
  const SyosetuImportDialog({
    super.key,
    this.initialInput,
    this.link,
    this.bookTitle,
    this.englishTitle,
    this.jobId,
    this.onStarted,
    this.droppedFile,
  });

  /// A book file dropped on the window, added with Add book.
  final String? droppedFile;

  final String? initialInput;

  /// Called when an import starts from this dialog.
  final VoidCallback? onStarted;

  /// The title of the book that loads more chapters.
  final String? bookTitle;

  /// The English title the library chat gave the novel.
  final String? englishTitle;

  /// An import already running (or done), shown again.
  final int? jobId;

  /// A novel link to fill in (picked in the novel search). Nothing starts
  /// until Import is pressed, so the options can be set first.
  final String? link;

  @override
  ConsumerState<SyosetuImportDialog> createState() =>
      _SyosetuImportDialogState();
}

class _SyosetuImportDialogState extends ConsumerState<SyosetuImportDialog> {
  late final _controller = TextEditingController(
    text: widget.initialInput ?? widget.link,
  );
  final _countController = TextEditingController(
    text: '$defaultSyosetuEpisodeBatch',
  );

  /// The chapter a new import starts at, to skip ones read elsewhere.
  final _startController = TextEditingController(text: '1');

  /// Whether to stop after the first (or next) few episodes.
  bool _limited = true;

  /// The series a new book joins; null makes it a series of its own.
  int? _seriesId;

  /// Add the book to read untranslated (`books.read_as_is`).
  bool _readAsIs = false;

  /// The earlier import of the novel typed in, if there is one.
  SyosetuCombinedFile? _previous;
  String? _previousFor;

  /// The import this dialog started; it keeps running when the dialog
  /// is closed.
  late int? _jobId = widget.jobId;

  /// A problem found before an import could start.
  String? _error;

  /// Importing a book file instead of a web novel.
  late bool _fromFile = widget.droppedFile != null;

  @override
  void initState() {
    super.initState();
    final dropped = widget.droppedFile;
    final parser = dropped == null
        ? null
        : InputStyleRegistry.findForFile(dropped);
    if (parser != null) {
      Future.microtask(() {
        if (mounted) ref.read(inputStyleIdProvider.notifier).state = parser.id;
      });
    }
    _controller.addListener(_lookUpPrevious);
    _lookUpPrevious();
  }

  @override
  void dispose() {
    _controller.dispose();
    _countController.dispose();
    _startController.dispose();
    super.dispose();
  }

  /// Finds whether the novel typed in was imported before, so the dialog
  /// can offer to add the next episodes instead of the first ones.
  Future<void> _lookUpPrevious() async {
    final ncode = SyosetuNovelRef.fromUserInput(_controller.text)?.fileKey;
    if (ncode == _previousFor) return;
    _previousFor = ncode;
    SyosetuCombinedFile? previous;
    if (ncode != null) {
      try {
        final dir = await syosetuImportDirectory();
        previous = await SyosetuCombinedFile.read(
          File(p.join(dir.path, '$ncode.html')),
        );
      } catch (e) {
        AppLogger().w('Could not read an earlier Syosetu import', error: e);
      }
    }
    if (!mounted || _previousFor != ncode) return;
    setState(() => _previous = previous);
  }

  int? get _maxNewEpisodes {
    if (!_limited) return null;
    final n = int.tryParse(_countController.text.trim());
    return n == null || n < 1 ? defaultSyosetuEpisodeBatch : n;
  }

  /// The chapter a new import starts at; an import that continues an
  /// earlier one goes on after its last chapter instead.
  int get _firstEpisode {
    if (_previous != null) return 1;
    final n = int.tryParse(_startController.text.trim());
    return n == null || n < 1 ? 1 : n;
  }

  WebNovelImports get _imports => ref.read(webNovelImportsProvider.notifier);

  void _start(String label, WebNovelImportStart run) {
    setState(() {
      _error = null;
      _jobId = _imports.start(
        label,
        run,
        projectId: _seriesId,
        name: widget.bookTitle,
        loadsMore: widget.initialInput != null,
        readAsIs: _readAsIs,
        englishTitle: widget.englishTitle,
      );
    });
    widget.onStarted?.call();
  }

  /// In a store build, asks once per run before a link to an 18+ site is
  /// imported, as the site itself would in a browser. False when the
  /// reader says they aren't 18 or older.
  Future<bool> _ageAllows(SyosetuNovelRef? novel) async {
    if (!asksAgeBeforeImport(
      storeBuild: ref.read(storeBuildProvider),
      confirmed: ref.read(adultConfirmedProvider),
      novel: novel,
    )) {
      return true;
    }
    final adult = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('syosetu-age-question'),
        title: const Text('Are you 18 or older?'),
        content: const Text(
          'This novel is on an 18+ site (Nocturne, Moonlight or Midnight), '
          'which is only for readers 18 or older.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("I'm 18 or older"),
          ),
        ],
      ),
    );
    if (adult != true) return false;
    ref.read(adultConfirmedProvider.notifier).state = true;
    return true;
  }

  Future<void> _importLink() async {
    final input = _controller.text.trim();
    if (input.isEmpty) return;
    if (widget.initialInput == null &&
        !await _ageAllows(SyosetuNovelRef.fromUserInput(input))) {
      return;
    }
    if (!mounted) return;
    final limit = _maxNewEpisodes;
    final first = _firstEpisode;
    _start(
      input,
      (importer, token, onProgress) => importer.importFromInput(
        input,
        maxNewEpisodes: limit,
        firstEpisode: first,
        cancel: token,
        onProgress: onProgress,
      ),
    );
  }

  /// Swaps this screen for the search chat, whose Import buttons open
  /// the Import screen again over the chat.
  void _findNovel() {
    final navigator = Navigator.of(context);
    navigator.pop();
    showNovelSearch(navigator.context);
  }

  Future<void> _importSavedPage() async {
    final String? path;
    try {
      path = await pickFileWithExtensions(const ['html', 'htm']);
    } on WrongFileTypeException catch (e) {
      if (mounted) setState(() => _error = '$e');
      return;
    }
    if (path == null) return;
    final html = await File(path).readAsString();
    if (!mounted || !await _ageAllows(SyosetuNovelRef.fromHtml(html))) return;
    if (!mounted) return;
    final limit = _maxNewEpisodes;
    final first = _firstEpisode;
    _start(
      p.basename(path),
      (importer, token, onProgress) => importer.importFromSavedHtml(
        html,
        maxNewEpisodes: limit,
        firstEpisode: first,
        cancel: token,
        onProgress: onProgress,
      ),
    );
  }

  /// Once an import is done while this dialog is open, the novel counts
  /// as imported before.
  Future<void> _openFinished(WebNovelImport job) async {
    if (!mounted) return;
    setState(() => _previousFor = null);
    unawaited(_lookUpPrevious());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final jobId = _jobId;
    final job = jobId == null
        ? null
        : ref.watch(
            webNovelImportsProvider.select(
              (jobs) => jobs.where((j) => j.id == jobId).firstOrNull,
            ),
          );
    if (jobId != null) {
      ref.listen<WebNovelImportStage?>(
        webNovelImportsProvider.select(
          (jobs) => jobs.where((j) => j.id == jobId).firstOrNull?.stage,
        ),
        (before, now) {
          final done = _imports.byId(jobId);
          if (now == WebNovelImportStage.done && done != null) {
            _openFinished(done);
          }
        },
      );
    }
    final running = job?.running ?? false;
    final downloading = job?.stage == WebNovelImportStage.downloading;
    final progress = job?.progress;
    final error = _error ?? job?.error;
    final result = job?.stage == WebNovelImportStage.done ? job?.result : null;
    final previous = result == null ? _previous : null;
    final appended = job?.appended;

    final fromFile = _fromFile && widget.initialInput == null;
    final showSource = widget.initialInput == null && !running;

    // Phones give the form the width and height; the default dialog
    // insets and paddings waste both.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: narrow
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 16)
          : null,
      titlePadding: narrow ? const EdgeInsets.fromLTRB(20, 14, 20, 0) : null,
      titleTextStyle: narrow ? theme.textTheme.titleLarge : null,
      contentPadding: narrow ? const EdgeInsets.fromLTRB(20, 10, 20, 0) : null,
      actionsPadding: narrow ? const EdgeInsets.fromLTRB(16, 4, 16, 8) : null,
      title: Text(
        widget.initialInput != null ? 'Load more chapters' : 'Import',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSource) ...[
                SegmentedButton<bool>(
                  key: const Key('import-source'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.cloud_download_outlined),
                      label: Text('Web novel'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.folder_open),
                      label: Text('Book file'),
                    ),
                  ],
                  selected: {fromFile},
                  onSelectionChanged: (s) =>
                      setState(() => _fromFile = s.first),
                ),
                const SizedBox(height: 16),
              ],
              if (fromFile)
                ..._fileOptions(context)
              else ...[
                const Text(
                  'A link to any page of the novel, or its code. Narou, '
                  'Nocturne, Moonlight, Midnight and Kakuyomu.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _controller,
                  enabled: !running,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Novel link or code',
                    hintText: 'https://ncode.syosetu.com/n1234ab/',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => running ? null : _importLink(),
                ),
                if (widget.initialInput == null && !running)
                  TextButton.icon(
                    key: const Key('find-novel'),
                    onPressed: _findNovel,
                    icon: const FindNovelIcon(),
                    label: const Text("Don't have a link? Find a novel"),
                  ),
                if (previous != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Already imported: ${previous.episodes.length} chapters'
                    '${previous.listedEpisodes == null ? '' : ' of ${previous.listedEpisodes} listed at the last import'}'
                    '. New chapters are added after them, and the '
                    'translation so far stays.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (widget.initialInput == null &&
                    previous == null &&
                    !running &&
                    result == null) ...[
                  const SizedBox(height: 12),
                  SeriesPicker(
                    value: _seriesId,
                    onChanged: (id) => setState(() => _seriesId = id),
                  ),
                  _titleSwitch(),
                ],
                const SizedBox(height: 8),
                _EpisodeLimit(
                  enabled: !running,
                  limited: _limited,
                  next: previous != null,
                  countController: _countController,
                  onLimitedChanged: (v) => setState(() => _limited = v),
                ),
                if (previous == null && widget.initialInput == null)
                  _StartChapter(
                    enabled: !running,
                    controller: _startController,
                  ),
                TextButton.icon(
                  onPressed: running ? null : _importSavedPage,
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('Or use a saved page (.html)'),
                ),
                if (downloading ||
                    progress != null && result == null && error == null) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: progress?.fraction),
                  const SizedBox(height: 6),
                  Text(
                    progress?.message ?? 'Starting…',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (downloading)
                    Text(
                      'You can close this window; the import goes on.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error, style: TextStyle(color: theme.colorScheme.error)),
                ],
                if (job?.otherProject != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'This novel is already a book of the series '
                    '"${job!.otherProject}", so it stays there.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (result != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${result.title}'
                    '${result.author == null ? '' : ' by ${result.author}'}',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    result.keptEpisodes > 0
                        ? (result.addedEpisodes == 0
                              ? 'No new chapters to add. The book has all '
                                    '${result.episodeCount}.'
                              : 'Added ${result.addedEpisodes} chapters; the '
                                    'book now has ${result.episodeCount}.')
                        : '${result.episodeCount} chapters ready to translate'
                              '${result.cachedEpisodes > 0 ? ' (${result.cachedEpisodes} from earlier downloads)' : ''}.',
                  ),
                  if (result.remainingEpisodes > 0)
                    Text(
                      '${result.remainingEpisodes} more chapters are listed. '
                      'Load them any time with "Load more chapters" in the '
                      "book's menu, or by importing this novel again.",
                      style: theme.textTheme.bodySmall,
                    ),
                  if (result.missingEpisodes.isNotEmpty)
                    Text(
                      'Could not download ${result.missingEpisodes.length} '
                      'chapter(s): ${_describe(result.missingEpisodes)}. '
                      'They are left out of the book.',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  if (appended is ChaptersAppended && appended.added > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'They are at the end of the chapter list.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (appended is ChaptersDoNotMatch) ...[
                    const SizedBox(height: 8),
                    Text(
                      "The book's stored chapters differ from the downloaded "
                      'ones from chapter ${appended.firstDifference} on, so the '
                      'new chapters were not added to it. To use them, delete '
                      "the book data (book menu) and open it again. That resets "
                      "this book's translation.",
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    _readAsIsSwitch(),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (downloading)
          TextButton(
            onPressed: () => _imports.cancel(jobId!),
            child: const Text('Stop'),
          ),
        if (running)
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Hide'),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(result == null ? 'Cancel' : 'Done'),
          ),
          if (fromFile && widget.droppedFile != null)
            FilledButton(
              key: const Key('import-dropped-file'),
              onPressed: () {
                final add = addBookFile(
                  context,
                  ref,
                  widget.droppedFile!,
                  projectId: _seriesId,
                  readAsIs: _readAsIs,
                );
                Navigator.of(context).pop();
                unawaited(add);
              },
              child: const Text('Add book'),
            )
          else if (fromFile)
            FilledButton(
              onPressed: () => pickAndAddBookFile(
                context,
                ref,
                projectId: _seriesId,
                readAsIs: _readAsIs,
                onPicked: () => Navigator.of(context).pop(),
              ),
              child: const Text('Choose file…'),
            )
          else if (result == null)
            FilledButton(
              onPressed: _importLink,
              child: Text(previous != null ? 'Load' : 'Import'),
            )
          else if (job?.bookId != null && widget.initialInput == null)
            FilledButton(
              key: const Key('open-imported-book'),
              onPressed: () => BookRoutes.openPage(context, job!.bookId!),
              child: const Text('Open book'),
            ),
        ],
      ],
    );
  }

  /// Whether to add the book just to read it, untranslated.
  Widget _readAsIsSwitch() => SwitchListTile(
    key: const Key('import-read-as-is'),
    contentPadding: EdgeInsets.zero,
    value: _readAsIs,
    onChanged: (v) => setState(() => _readAsIs = v),
    title: const Text('Just read it, without translating'),
    subtitle: const Text('You can translate it later.'),
  );

  /// Whether every new book gets a translated title as it arrives.
  Widget _titleSwitch() => SwitchListTile(
    key: const Key('import-translate-title'),
    contentPadding: EdgeInsets.zero,
    value: ref.watch(translateNewTitlesProvider),
    onChanged: ref.read(translateNewTitlesProvider.notifier).set,
    title: const Text('Translate the titles of new books'),
    subtitle: const Text('Asks the AI for the title alone.'),
  );

  /// Settings for adding a book file: its format.
  List<Widget> _fileOptions(BuildContext context) {
    final inputStyleId = ref.watch(inputStyleIdProvider);
    final dropped = widget.droppedFile;
    return [
      if (dropped != null)
        Row(
          children: [
            const Icon(Icons.insert_drive_file_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                p.basename(dropped),
                key: const Key('import-dropped-name'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        )
      else
        const Text(
          'An EPUB, a translation file (.honyaku) or a saved Syosetu page.',
        ),
      const SizedBox(height: 12),
      SeriesPicker(
        value: _seriesId,
        onChanged: (id) => setState(() => _seriesId = id),
      ),
      // A translation file brings its translation and its format.
      if (dropped == null || !TranslationFile.isPath(dropped)) ...[
        _readAsIsSwitch(),
        if (!_readAsIs) _titleSwitch(),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Format'),
            DropdownButton<String>(
              key: const Key('import-format'),
              value: inputStyleId,
              items: [
                for (final p in InputStyleRegistry.all)
                  DropdownMenuItem(value: p.id, child: Text(p.displayName)),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref.read(inputStyleIdProvider.notifier).state = value;
                }
              },
            ),
          ],
        ),
      ],
    ];
  }

  static String _describe(List<int> numbers) {
    final shown = numbers.take(10).join(', ');
    return numbers.length > 10 ? '$shown, …' : shown;
  }
}

/// "Start at chapter [1]", for skipping the chapters read elsewhere.
class _StartChapter extends StatelessWidget {
  const _StartChapter({required this.enabled, required this.controller});

  final bool enabled;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 12, top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Start at chapter'),
              const SizedBox(width: 8),
              SizedBox(
                width: 64,
                child: TextField(
                  key: const Key('syosetu-start-chapter'),
                  controller: controller,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Skips the chapters before it.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Only the first [10] episodes" (or "next" for a novel imported before).
class _EpisodeLimit extends StatelessWidget {
  const _EpisodeLimit({
    required this.enabled,
    required this.limited,
    required this.next,
    required this.countController,
    required this.onLimitedChanged,
  });

  final bool enabled;
  final bool limited;
  final bool next;
  final TextEditingController countController;
  final ValueChanged<bool> onLimitedChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Checkbox(
              key: const Key('syosetu-limit'),
              value: limited,
              onChanged: enabled ? (v) => onLimitedChanged(v ?? false) : null,
            ),
            GestureDetector(
              onTap: enabled ? () => onLimitedChanged(!limited) : null,
              child: Text(next ? 'Only the next' : 'Only the first'),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 64,
              child: TextField(
                key: const Key('syosetu-limit-count'),
                controller: countController,
                enabled: enabled && limited,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text('chapters'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            limited
                ? (next
                      ? 'Load the rest later the same way.'
                      : 'A sample to check the story; load more later from '
                            "the book's menu.")
                : (next
                      ? 'Every remaining chapter is downloaded.'
                      : 'Every chapter is downloaded.'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      ],
    );
  }
}

/// Where a new book goes: a series of its own (the default), or a series
/// that is there already, for another volume of it.
class SeriesPicker extends ConsumerWidget {
  const SeriesPicker({super.key, required this.value, required this.onChanged});

  /// The chosen series, or null for a new one.
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider).value ?? const [];
    final known = value == null || projects.any((p) => p.id == value);
    return DropdownButtonFormField<int?>(
      key: const Key('import-series'),
      initialValue: known ? value : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Add to',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text('A new series of its own'),
        ),
        for (final project in projects)
          DropdownMenuItem<int?>(
            value: project.id,
            child: Text(project.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
