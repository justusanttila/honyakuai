import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/language/book_language_detection.dart';
import '../../../core/language/languages.dart';
import 'book_language_dialog.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/translation_providers.dart';
import '../../../core/utils/open_link.dart';
import '../../../core/utils/platform_files.dart';
import '../../../core/utils/story_dates.dart';
import '../../../services/app_logger.dart';
import '../../input/domain/input_style_registry.dart';
import '../../input/domain/syosetu_html_parser.dart';
import '../../input/presentation/scene_gaps_provider.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../projects/presentation/project_controller.dart';
import '../../reader/domain/reader_document.dart';
import '../../reader/presentation/reader_providers.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/novel_search.dart';
import '../../translation/presentation/widgets/chapter_selection/chapter_selection_loader.dart';
import '../../translation/presentation/widgets/syosetu_import_dialog.dart';
import '../../translation/presentation/widgets/web_novel_import_bar.dart';
import '../data/book_image_store.dart';
import '../../account/account_providers.dart';
import '../../account/domain/library_sync.dart';
import '../domain/book_details_service.dart';
import '../domain/book_download.dart';
import 'book_cover.dart';
import 'book_details_jobs.dart';
import 'book_navigation.dart';
import 'book_queue_card.dart';
import 'library_layout.dart';
import 'book_providers.dart';
import 'shelves_ui.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// A book's page: what the story is, how much of it is loaded and
/// translated, and the way back into reading it or working on it.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({super.key, required this.bookId, this.inPane = false});

  final String bookId;

  /// Whether the page shows beside the list of a split library rather
  /// than as a page of its own.
  final bool inPane;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  bool _lookingUp = false;
  bool _showOriginal = false;

  /// How long details looked up on the site count as fresh. After that,
  /// opening the page looks again, so new chapters show.
  static const _detailsKeep = Duration(hours: 6);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  /// Stores the chapters of a book that was never opened, so its counts
  /// are right, and looks the web novel's details up when they are old.
  Future<void> _prepare() async {
    final db = ref.read(databaseProvider);
    final book = await db.booksDao.getBook(widget.bookId);
    if (book == null || !mounted) return;
    if (book.downloadState != null) {
      // Only in the cloud: it downloads first, then is prepared as any.
      if (await _download() && mounted) await _prepare();
      return;
    }
    final path = book.epubPath;
    if (path != null &&
        !await db.chapterBatchJunctionDao.bookHasChapters(book.id) &&
        mounted &&
        ref.read(currentBookIdProvider) == book.id) {
      try {
        await loadChapterSelectionBatches(
          ref: ref,
          epubPath: path,
          bookId: book.id,
        );
      } catch (e) {
        AppLogger().w('Could not load the chapters of ${book.id}: $e');
      }
    }
    // The language the book is written in, worked out once from its text;
    // asked only when the text does not make it clear.
    try {
      final language = await BookLanguageDetection.ensure(
        db,
        ref.read(sharedPreferencesProvider),
        book.id,
      );
      if (language == Languages.unknown && mounted) {
        final current = await db.booksDao.getBook(book.id);
        if (current != null && mounted) {
          await chooseBookLanguage(context, ref, current, unsure: true);
        }
      }
    } catch (e) {
      AppLogger().w('Could not work out the language of ${book.id}: $e');
    }
    // A web novel imported before pictures were stored gets them now, in
    // the background, so it reads and exports offline.
    if (book.isWebNovel) {
      unawaited(
        ref
            .read(bookImageStoreProvider)
            .storeFromWeb(book.id)
            .then<void>(
              (_) {},
              onError: (Object e) =>
                  AppLogger().w('Could not download pictures: $e'),
            ),
      );
    }
    // An EPUB stored before covers were kept finds its own now.
    if (!book.isWebNovel && book.coverPicture == null) {
      try {
        await ref.read(bookImageStoreProvider).ensureCover(book.id);
      } catch (e) {
        AppLogger().w('Could not find the cover of ${book.id}: $e');
      }
    }
    if (book.isWebNovel && book.sourceUrl == null) {
      await _keepSourceUrls(book);
    }
    // An older import gets back the scene breaks it lost.
    if (book.isWebNovel) {
      unawaited(ref.read(sceneGapsProvider(book.id).future));
    }
    final checked = book.detailsUpdatedAt;
    if (book.isWebNovel &&
        (checked == null ||
            DateTime.now().difference(checked) > _detailsKeep)) {
      await _refresh(quiet: true);
    }
  }

  /// Notes the site pages of a web novel imported before they were kept,
  /// from its file, so "Open original page" works for it too.
  Future<void> _keepSourceUrls(Book book) async {
    final path = book.epubPath;
    if (path == null || !await File(path).exists()) return;
    try {
      // Parsed on a worker isolate: the file holds every chapter.
      final parsed = await Isolate.run(() => SyosetuHtmlParser().parse(path));
      await ref
          .read(translationRepositoryProvider)
          .fillSourceUrls(
            bookId: book.id,
            bookUrl: parsed.sourceUrl,
            chapters: parsed.chapters,
          );
    } catch (e) {
      AppLogger().w('Could not note the pages of ${book.id}: $e');
    }
  }

  Future<void> _refresh({bool quiet = false}) async {
    if (_lookingUp) return;
    setState(() => _lookingUp = true);
    final snacks = Snacks.of(context);
    try {
      final db = ref.read(databaseProvider);
      final before = (await db.booksDao.getBook(widget.bookId))?.totalChapters;
      final found = await ref
          .read(bookDetailsServiceProvider)
          .refresh(widget.bookId);
      if (quiet) return;
      if (!found) {
        snacks.warning('The site did not answer. Try later.');
        return;
      }
      final after = (await db.booksDao.getBook(widget.bookId))?.totalChapters;
      snacks.info(refreshSummary(before: before, after: after));
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  void _translateDetails(Book book) {
    if (ref.read(aiServiceProvider) == null) {
      Snacks.of(context).warning('Choose a model in Settings first.');
      return;
    }
    // Shown once it is there, whatever was looked at before.
    setState(() => _showOriginal = false);
    ref
        .read(bookDetailsJobsProvider.notifier)
        .start(book.id, title: book.shownTitle);
  }

  bool _downloading = false;
  String? _downloadError;

  /// Downloads the book from the cloud. Returns whether it is here now.
  Future<bool> _download() async {
    if (_downloading) return false;
    final sync = await ref.read(librarySyncProvider.future);
    if (!mounted) return false;
    if (sync == null || sync.account == null) {
      setState(() => _downloadError = 'Sign in to sync to download it.');
      return false;
    }
    setState(() {
      _downloading = true;
      _downloadError = null;
    });
    try {
      await sync.download(widget.bookId);
      final here = await sync.isDownloaded(widget.bookId);
      if (!here && mounted) {
        setState(
          () => _downloadError = switch (sync.status) {
            LibrarySyncStatus.offline =>
              'The cloud can\'t be reached. It downloads once you are online.',
            LibrarySyncStatus.locked =>
              'This device has to be approved in Settings → Sync first.',
            _ => 'It could not be downloaded: ${sync.error ?? 'try again'}.',
          },
        );
      }
      return here;
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(bookProvider(widget.bookId)).value;
    if (book == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ref.watch(bookProvider(widget.bookId)).isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Center(child: Text('This book is no longer stored.')),
      );
    }
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).value?[book.id];
    final running =
        ref.watch(activeRunProvider.select((run) => run?.bookId)) == book.id;
    final detailsJob = ref.watch(bookDetailsJobProvider(book.id));
    final novel = book.isWebNovel
        ? ref.watch(syosetuNovelOfBookProvider(book.epubPath)).value
        : null;
    final position = ref.watch(readerPositionProvider(book.id));
    final dates = storyDatesLabel(
      started: book.storyStartedAt,
      latest: book.latestChapterAt,
      finished: book.storyStatus == 'finished',
      shortStory: book.storyStatus == 'short story',
    );
    final readAsIs = book.readAsIs;
    final canRead = readAsIs
        ? (ref.watch(chapterCountsProvider).value?[book.id]?.stored ??
                  0) >
              0
        : ref.watch(hasTranslatedChaptersProvider(book.id)).value ??
              false;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    // A series of several books is named on the page; a series of one is
    // the book itself.
    final seriesBooks = (ref.watch(allBooksProvider).value ?? const [])
        .where((b) => b.projectId == book.projectId)
        .length;
    final series = seriesBooks > 1
        ? (ref.watch(projectsProvider).value ?? const [])
              .where((p) => p.id == book.projectId)
              .firstOrNull
        : null;

    final stored = counts?.stored;
    final translated = counts?.translated ?? 0;
    final total = book.totalChapters;
    // A novel imported from a later chapter goes on after its last one.
    final range = novel == null
        ? null
        : ref
              .watch(webNovelChapterRangeProvider((book.epubPath, stored)))
              .value;

    final synopsis = _showOriginal
        ? book.synopsis
        : (book.translatedSynopsis ?? book.synopsis);
    final tags = !_showOriginal && book.translatedTagList.isNotEmpty
        ? book.translatedTagList
        : book.tagList;
    final hasTranslatedDetails =
        (book.translatedSynopsis ?? '').isNotEmpty ||
        book.translatedTagList.isNotEmpty;

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BookCover(
          book: book,
          width: wide ? 120 : 88,
          onTap: () => showCoverSheet(context, ref, book),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => showBookTitleDialog(context, ref, book),
                child: Text(
                  book.shownTitle,
                  style: wide
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.titleLarge,
                ),
              ),
              if (book.shownTitle != book.title) ...[
                const SizedBox(height: 4),
                Text(
                  book.title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if ((book.author ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  book.translatedAuthor?.isNotEmpty == true
                      ? book.translatedAuthor!
                      : book.author!,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (series != null) _Pill('Series: ${series.name}'),
                  if (novel != null) _Pill(novel.siteName),
                  if (range != null && range.first > 1)
                    _Pill('From chapter ${range.first}'),
                  if (book.storyStatus != null) _Pill(book.storyStatus!),
                  if (readAsIs) const _Pill('Read as is'),
                  if (running) const _Pill('Translating now'),
                ],
              ),
              if (dates != null) ...[
                const SizedBox(height: 6),
                Text(
                  dates,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final stats = _ChapterStats(
      total: total,
      stored: stored,
      translated: translated,
      lookingUp: _lookingUp,
      readAsIs: readAsIs,
    );

    final chapterLabel = _chapterLabel(position);
    final readButton = FilledButton.icon(
      key: const Key('book-read'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: canRead ? () => BookRoutes.openReader(context, book.id) : null,
      icon: const Icon(Icons.chrome_reader_mode_outlined),
      label: Text(position == null ? 'Start reading' : 'Continue reading'),
    );

    // Review, loading more chapters and queueing live on the Translate
    // screen it opens. A book read as is starts being translated with it.
    final translateButton = readAsIs
        ? OutlinedButton.icon(
            key: const Key('book-translate'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => _translateInstead(book),
            icon: const Icon(Icons.translate),
            label: const Text('Translate this book'),
          )
        : FilledButton.tonalIcon(
            key: const Key('book-translate'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => BookRoutes.openWork(context, book.id),
            icon: const Icon(Icons.translate),
            label: const Text('Translate'),
          );

    final about = <Widget>[
      if ((synopsis ?? '').trim().isNotEmpty || tags.isNotEmpty)
        Row(
          children: [
            Expanded(child: Text('About', style: theme.textTheme.titleMedium)),
            if (hasTranslatedDetails)
              TextButton(
                onPressed: () => setState(() => _showOriginal = !_showOriginal),
                child: Text(
                  _showOriginal ? 'Show translation' : 'Show original',
                ),
              ),
          ],
        ),
      if ((synopsis ?? '').trim().isNotEmpty) _Synopsis(text: synopsis!.trim()),
      if (tags.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tag in tags)
              Chip(
                label: Text(tag),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
          ],
        ),
      ],
      if (book.detailsNeedTranslation || detailsJob != null) ...[
        const SizedBox(height: 12),
        _TranslateDetails(
          job: detailsJob,
          onTranslate: () => _translateDetails(book),
        ),
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          _BookMenu(
            book: book,
            running: running,
            webNovel: novel != null,
            novel: novel,
            onRefresh: _refresh,
            inPane: widget.inPane,
          ),
        ],
      ),
      body: Column(
        children: [
          const WebNovelImportBar(),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 24 : 16,
                    8,
                    wide ? 24 : 16,
                    32,
                  ),
                  children: [
                    header,
                    const SizedBox(height: 20),
                    if (book.downloadState != null) ...[
                      _CloudPanel(
                        downloading:
                            _downloading ||
                            book.downloadState == BookDownload.downloading,
                        error: _downloadError,
                        onDownload: () async {
                          if (await _download() && mounted) await _prepare();
                        },
                      ),
                    ] else ...[
                      stats,
                      BookQueueCard(bookId: book.id),
                      const SizedBox(height: 20),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final readNote = chapterLabel != null || !canRead
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    canRead
                                        ? chapterLabel!
                                        : readAsIs
                                        ? 'The chapters are still being stored.'
                                        : 'Translate some chapters to start '
                                              'reading.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                )
                              : null;
                          // Wide enough: reading and translating side by
                          // side, the note on where reading goes on under
                          // its button.
                          if (constraints.maxWidth >= 520) {
                            return Row(
                              key: const Key('book-actions-row'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [readButton, ?readNote],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: translateButton,
                                  ),
                                ),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              readButton,
                              ?readNote,
                              const SizedBox(height: 12),
                              translateButton,
                            ],
                          );
                        },
                      ),
                    ],
                    if (about.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const Divider(),
                      const SizedBox(height: 8),
                      ...about,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Stops reading [book] as is and opens its Translate tab. The reader
  /// shows the translation from then on.
  Future<void> _translateInstead(Book book) async {
    await ref.read(databaseProvider).booksDao.setReadAsIs(book.id, false);
    if (!mounted) return;
    Snacks.of(context).info(
      'The reader now shows the translation. Choose chapters to translate.',
    );
    await BookRoutes.openWork(context, book.id);
  }

  /// "Chapter 12: The title" for the place the reader was left at.
  String? _chapterLabel(ReaderPosition? position) {
    if (position == null) return null;
    final id = chapterIdOfKey(position.chapterKey);
    if (id == null) return null;
    final chapter = ref.watch(_chapterProvider(id)).value;
    if (chapter == null) return null;
    final title = chapter.translatedTitle.isNotEmpty
        ? chapter.translatedTitle
        : chapter.title;
    final number =
        chapter.chapterIndex +
        1 +
        ref.watch(chapterNumberOffsetProvider(chapter.bookId));
    return title.isEmpty ? 'At chapter $number' : 'At chapter $number: $title';
  }
}

final _chapterProvider = FutureProvider.autoDispose.family<Chapter?, int>(
  (ref, id) => ref.watch(databaseProvider).chaptersDao.getChapter(id),
);

/// In place of reading and translating, for a book whose content is only
/// in the cloud: it is downloading, or can be.
class _CloudPanel extends StatelessWidget {
  const _CloudPanel({
    required this.downloading,
    required this.error,
    required this.onDownload,
  });

  final bool downloading;
  final String? error;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('book-cloud'),
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    downloading
                        ? 'Downloading this book from the cloud…'
                        : 'This book is in the cloud, not on this device.',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            if (downloading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (error case final error?) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (!downloading) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('book-download'),
                onPressed: onDownload,
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('Download'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

/// The Translate book details button, and in its place how far that is while
/// it runs. The work belongs to the app, not to this page, so it shows the
/// same when the page is opened again.
class _TranslateDetails extends StatelessWidget {
  const _TranslateDetails({required this.job, required this.onTranslate});

  final BookDetailsJob? job;
  final VoidCallback onTranslate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final job = this.job;
    final busy = job?.busy ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          key: const Key('translate-details'),
          onPressed: busy ? null : onTranslate,
          icon: busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome, size: 18),
          label: Text(
            busy ? 'Translating book details…' : 'Translate book details',
          ),
        ),
        if (job != null) ...[
          const SizedBox(height: 6),
          Text(
            busy ? job.activity : 'Not translated: ${job.error}',
            key: const Key('translate-details-note'),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: busy
                  ? theme.colorScheme.onSurfaceVariant
                  : theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// Chapters on the site, loaded into the app, and translated.
class _ChapterStats extends StatelessWidget {
  const _ChapterStats({
    required this.total,
    required this.stored,
    required this.translated,
    required this.lookingUp,
    this.readAsIs = false,
  });

  final int? total;
  final int? stored;
  final int translated;
  final bool lookingUp;

  /// The book is read untranslated: the bar shows what is loaded.
  final bool readAsIs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget stat(String value, String label, {Key? key}) => Expanded(
      child: Column(
        key: key,
        children: [
          Text(value, style: theme.textTheme.headlineSmall),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    final of = total ?? stored;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        child: Column(
          children: [
            Row(
              children: [
                if (total != null)
                  stat('$total', 'on the site', key: const Key('stat-total')),
                stat(
                  stored == null ? '–' : '$stored',
                  'loaded',
                  key: const Key('stat-loaded'),
                ),
                if (!readAsIs)
                  stat(
                    '$translated',
                    'translated',
                    key: const Key('stat-translated'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 6,
                value: of == null || of == 0
                    ? (lookingUp ? null : 0)
                    : ((readAsIs ? stored ?? 0 : translated) / of).clamp(
                        0.0,
                        1.0,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The whole synopsis.
class _Synopsis extends StatelessWidget {
  const _Synopsis({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SelectableText(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
      ),
    );
  }
}

/// What the novel search is told about [book].
LibraryBookContext libraryBookContext(Book book, SyosetuNovelRef? novel) {
  final tags = book.translatedTagList.isNotEmpty
      ? book.translatedTagList
      : book.tagList;
  final synopsis = (book.translatedSynopsis ?? '').trim().isNotEmpty
      ? book.translatedSynopsis
      : book.synopsis;
  return LibraryBookContext(
    title: book.shownTitle,
    originalTitle: book.title,
    site: novel?.siteName,
    code: novel?.ncode,
    synopsis: synopsis,
    tags: tags,
  );
}

/// Opens Find a novel with [book] attached to the open chat's next
/// message, to ask about it or for stories like it. A new chat started
/// there keeps it attached. A novel picked there is imported as usual.
Future<void> searchFromBook(
  BuildContext context,
  WidgetRef ref,
  Book book,
  SyosetuNovelRef? novel,
) async {
  ref.read(novelSearchProvider).attachBook(libraryBookContext(book, novel));
  await findAndImportNovel(context);
}

/// What a check of the site found, in a line.
String refreshSummary({int? before, int? after}) {
  if (after == null) return 'Checked the site; it lists no chapter count.';
  if (before != null && after > before) {
    final n = after - before;
    return '$n new ${n == 1 ? 'chapter' : 'chapters'} on the site '
        '($after now). Load them from Translate.';
  }
  return 'Checked the site: $after chapters, nothing new.';
}

class _BookMenu extends ConsumerWidget {
  const _BookMenu({
    required this.book,
    required this.running,
    required this.webNovel,
    required this.onRefresh,
    required this.inPane,
    this.novel,
  });

  final Book book;
  final bool inPane;
  final bool running;
  final bool webNovel;
  final SyosetuNovelRef? novel;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider).value ?? const [];
    final others = [
      for (final p in projects)
        if (p.id != book.projectId) p,
    ];
    final controller = ref.read(projectControllerProvider);
    // The only book of its series has a series of its own already.
    final alone =
        (ref.watch(allBooksProvider).value ?? const [])
            .where((b) => b.projectId == book.projectId)
            .length <=
        1;
    // The novel's page on its site, kept at import (or known from its file).
    final original = book.sourceUrl ?? novel?.indexUri().toString();
    final sync = ref.watch(librarySyncProvider).value;
    final syncs = sync?.account != null;
    return PopupMenuButton<Object>(
      tooltip: 'Book options',
      onSelected: (action) async {
        if (action == 'move') {
          final target = await _pickSeries(context, others, newSeries: !alone);
          if (target == null) return;
          if (target is Project) {
            await controller.moveBook(book, target.id);
          } else {
            await controller.moveToNewSeries(book, book.shownTitle);
          }
          // Moving closes the book; open it again in its new series.
          if (context.mounted) await BookRoutes.openPage(context, book.id);
        } else if (action == 'shelves') {
          final projectId = book.projectId;
          if (projectId == null) return;
          await showShelvesDialog(
            context,
            ref,
            projectId: projectId,
            title: alone
                ? book.shownTitle
                : projects.where((p) => p.id == projectId).firstOrNull?.name ??
                      book.shownTitle,
          );
        } else if (action == 'as-is') {
          await ref
              .read(databaseProvider)
              .booksDao
              .setReadAsIs(book.id, !book.readAsIs);
          if (context.mounted) {
            Snacks.of(context).info(
              book.readAsIs
                  ? 'The reader shows the translation again.'
                  : 'The reader shows the original text now.',
            );
          }
        } else if (action == 'title') {
          await editBookTitle(context, ref, book);
        } else if (action == 'cover') {
          await showCoverSheet(context, ref, book);
        } else if (action == 'language') {
          await chooseBookLanguage(context, ref, book);
        } else if (action == 'search') {
          await searchFromBook(context, ref, book, novel);
        } else if (action == 'refresh') {
          await onRefresh();
        } else if (action == 'original' && original != null) {
          await openInBrowser(context, original);
        } else if (action == 'locate') {
          await _locate(context, ref);
        } else if (action == 'undownload') {
          await _removeDownload(context, ref);
        } else if (action == 'delete') {
          final ok = await confirmDelete(
            context,
            title: 'Delete "${book.shownTitle}"?',
            message: syncs
                ? 'Its text, translation and chat go from all your devices '
                      'and the cloud. To free space here only, use Remove '
                      'download.'
                : 'Its text, translation and chat are deleted. The series\' '
                      'glossary stays.',
          );
          if (!ok) return;
          await controller.deleteBook(book);
          ref.invalidate(translatedChaptersProvider(book.id));
          ref.invalidate(translatedBatchesProvider(book.id));
          if (!context.mounted) return;
          if (inPane) {
            ref.read(libraryPaneProvider.notifier).state = null;
          } else {
            Navigator.of(context).maybePop();
          }
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          key: const Key('book-shelves'),
          value: 'shelves',
          child: Text(alone ? 'Shelves…' : 'Series shelves…'),
        ),
        PopupMenuItem(
          key: const Key('book-read-as-is'),
          value: 'as-is',
          enabled: !running,
          child: Text(
            book.readAsIs ? 'Read the translation' : 'Read without translating',
          ),
        ),
        const PopupMenuItem(value: 'title', child: Text('Edit title…')),
        const PopupMenuItem(
          key: Key('book-set-cover'),
          value: 'cover',
          child: Text('Set cover…'),
        ),
        PopupMenuItem(
          key: const Key('book-language'),
          value: 'language',
          enabled: !running,
          child: Text('Language: ${Languages.nameOf(book.language)}…'),
        ),
        const PopupMenuItem(
          key: Key('book-add-to-search'),
          value: 'search',
          child: Text('Add to search chat'),
        ),
        if (webNovel)
          const PopupMenuItem(
            value: 'refresh',
            child: Text('Check for new chapters'),
          ),
        if (original != null)
          const PopupMenuItem(
            key: Key('book-open-original'),
            value: 'original',
            child: Text('Open original page'),
          ),
        if (!alone || others.isNotEmpty)
          PopupMenuItem(
            value: 'move',
            enabled: !running,
            child: const Text('Move to…'),
          ),
        PopupMenuItem(
          value: 'locate',
          enabled: !running,
          child: const Text('Locate file…'),
        ),
        if (syncs && book.downloadState == null)
          PopupMenuItem(
            key: const Key('book-remove-download'),
            value: 'undownload',
            enabled: !running,
            child: const Text('Remove download…'),
          ),
        PopupMenuItem(
          value: 'delete',
          enabled: !running,
          child: const Text('Delete book data…'),
        ),
      ],
    );
  }

  /// Asks which series to move the book to: another series, or (with
  /// [newSeries]) a new one of its own. Long names wrap.
  static Future<Object?> _pickSeries(
    BuildContext context,
    List<Project> series, {
    required bool newSeries,
  }) => showDialog<Object>(
    context: context,
    builder: (context) => SimpleDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 8, 4, 0),
      contentPadding: const EdgeInsets.only(bottom: 8),
      title: Row(
        children: [
          const Expanded(child: Text('Move to')),
          IconButton(
            key: const Key('move-close'),
            tooltip: 'Cancel',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      children: [
        if (newSeries)
          ListTile(
            key: const Key('move-new-series'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.add),
            title: const Text('A new series of its own'),
            subtitle: const Text('With a copy of this series\' glossary'),
            onTap: () => Navigator.of(context).pop('new'),
          ),
        for (final project in series)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: Text(project.name),
            onTap: () => Navigator.of(context).pop(project),
          ),
      ],
    ),
  );

  /// Frees this device of the book, keeping it in the cloud.
  Future<void> _removeDownload(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove "${book.shownTitle}" from this device?'),
        content: const Text(
          'It stays in the cloud. Opening it downloads it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('book-remove-download-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove download'),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !context.mounted) return;
    final snacks = Snacks.of(context);
    final sync = await ref.read(librarySyncProvider.future);
    if (sync == null) return;
    try {
      await sync.removeDownload(book.id);
      ref.invalidate(translatedChaptersProvider(book.id));
      ref.invalidate(translatedBatchesProvider(book.id));
      ref.read(bookStructureRevisionProvider.notifier).state++;
      snacks.info('Removed from this device. It stays in the cloud.');
    } catch (e) {
      snacks.warning('Could not remove the download: it has to sync first. $e');
    }
  }

  Future<void> _locate(BuildContext context, WidgetRef ref) async {
    final String? path;
    try {
      path = await pickFileWithExtensions([
        for (final parser in InputStyleRegistry.all)
          for (final e in parser.supportedExtensions) e.replaceAll('.', ''),
      ], keepIn: 'books');
    } on WrongFileTypeException catch (e) {
      if (context.mounted) {
        Snacks.of(context).warning('$e');
      }
      return;
    }
    if (path == null) return;
    try {
      await ref.read(projectControllerProvider).locate(book, path);
      ref.invalidate(bookFileExistsProvider);
    } on ArgumentError catch (e) {
      if (context.mounted) {
        Snacks.of(context).error('${e.message}');
      }
    }
  }
}

/// Asks before deleting something.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            'Delete',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    ),
  );
  return ok ?? false;
}
