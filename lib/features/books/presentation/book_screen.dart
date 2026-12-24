import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/language/book_language_detection.dart';
import '../../../core/language/languages.dart';
import 'book_language_dialog.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/translation_providers.dart';
import '../../../core/utils/open_link.dart';
import '../../../core/utils/story_dates.dart';
import '../../../services/app_logger.dart';
import '../../projects/presentation/book_title_dialog.dart';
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
import '../../follow/presentation/follow_button.dart';
import '../domain/book_details_service.dart';
import '../domain/book_download.dart';
import 'book_cover.dart';
import 'details_and_titles_sheet.dart';
import 'english_release_link.dart';
import 'export_dialog.dart';
import 'book_navigation.dart';
import 'book_queue_card.dart';
import 'book_settings_screen.dart';
import 'book_providers.dart';
import 'read_button.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// A book's page: what the story is, how much of it is loaded,
/// translated and read, and the way back into reading it or working on it.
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
        !await db.paragraphsDao.bookHasChapters(book.id) &&
        mounted &&
        ref.read(currentBookIdProvider) == book.id) {
      try {
        await loadBookChapters(ref: ref, epubPath: path, bookId: book.id);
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
    final checked = book.detailsUpdatedAt;
    if (book.isWebNovel &&
        (checked == null ||
            DateTime.now().difference(checked) > _detailsKeep)) {
      await _refresh(quiet: true);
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
    final allCounts = ref.watch(chapterCountsProvider).value;
    final counts = allCounts?[book.id];
    final running =
        ref.watch(activeRunProvider.select((run) => run?.bookId)) == book.id;
    final novel = book.isWebNovel
        ? ref.watch(syosetuNovelOfBookProvider(book.id))
        : null;
    final position = ref.watch(readerPositionProvider(book.id));
    final dates = storyDatesLabel(
      started: book.storyStartedAt,
      latest: book.latestChapterAt,
      finished: book.storyStatus == 'finished',
      shortStory: book.storyStatus == 'short story',
    );
    final readAsIs = book.readAsIs;
    // With nothing translated the reader opens on the offer to translate
    // the first chapter.
    final canRead = (counts?.stored ?? 0) > 0;
    final anyTranslated =
        readAsIs ||
        (ref.watch(hasTranslatedChaptersProvider(book.id)).value ?? false);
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

    // A book with nothing loaded has no counts of its own.
    final stored = allCounts == null ? null : counts?.stored ?? 0;
    final translated = counts?.translated ?? 0;
    final total = book.totalChapters;
    // A novel imported from a later chapter goes on after its last one.
    final range = novel == null
        ? null
        : ref.watch(webNovelChapterRangeProvider(book.id)).value;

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
              if (book.isWebNovel) FollowHiddenNote(book: book),
              if (dates != null) ...[
                const SizedBox(height: 6),
                Text(
                  dates,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (Languages.baseOf(book.language) == Languages.japanese)
                EnglishReleaseLink(title: book.title),
            ],
          ),
        ),
      ],
    );

    final progress = _ChapterProgress(
      total: total,
      stored: stored,
      translated: translated,
      read: counts?.read ?? 0,
      lookingUp: _lookingUp,
      readAsIs: readAsIs,
    );

    final chapterLabel = _chapterLabel(position);
    final readButton = ReadButton(
      key: const Key('book-read'),
      bookId: book.id,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: canRead ? () => BookRoutes.openReader(context, book.id) : null,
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
      const SizedBox(height: 12),
      DetailsAndTitlesButton(bookId: book.id, showsNote: true),
    ];

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (book.isWebNovel) FollowButton(book: book),
          _BookMenu(
            book: book,
            webNovel: novel != null,
            novel: novel,
            onAsk: () => searchFromBook(context, ref, book, novel),
            canExport:
                ref.watch(hasTranslatedChaptersProvider(book.id)).value ??
                false,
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
                        arrived: ref.watch(bookArrivedProvider(book.id)).value,
                        readButton: canRead && anyTranslated
                            ? readButton
                            : null,
                        onDownload: () async {
                          if (await _download() && mounted) await _prepare();
                        },
                      ),
                    ] else ...[
                      progress,
                      BookQueueCard(bookId: book.id),
                      const SizedBox(height: 20),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final readNote =
                              chapterLabel != null || !canRead || !anyTranslated
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    !canRead
                                        ? 'The chapters are still being stored.'
                                        : chapterLabel ??
                                              'Nothing is translated yet. You '
                                                  'can start with the first '
                                                  'chapter.',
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
    this.arrived,
    this.readButton,
  });

  final bool downloading;
  final String? error;

  /// How much of it has come.
  final ({int here, int listed, bool ready})? arrived;

  /// Shown once the chapter to read on from has come, while the rest does.
  final Widget? readButton;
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
              LinearProgressIndicator(
                value: switch (arrived) {
                  (:final here, :final listed, ready: _) when here > 0 =>
                    here / listed,
                  _ => null,
                },
              ),
              if (arrived case (:final here, :final listed, :final ready)?
                  when here > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '$here of $listed chapters are here.'
                  '${ready && readButton != null ? ' You can read while the rest '
                            'download.' : ''}',
                  key: const Key('book-arrived'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
            if (readButton case final button? when arrived?.ready ?? false) ...[
              const SizedBox(height: 12),
              button,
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

/// How far the book has come, a bar for each step: chapters read,
/// translated and loaded, each out of the step after it, so a long novel's
/// bars show something from its first chapters on.
class _ChapterProgress extends StatelessWidget {
  const _ChapterProgress({
    required this.total,
    required this.stored,
    required this.translated,
    required this.read,
    required this.lookingUp,
    this.readAsIs = false,
  });

  /// How many chapters the site has; null for a book file, or while not
  /// known.
  final int? total;
  final int? stored;
  final int translated;
  final int read;
  final bool lookingUp;

  /// The book is read untranslated: what is read is out of what is loaded.
  final bool readAsIs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final loaded = stored;

    TableRow row(String name, int? count, int? of, {required Key key}) {
      // A site can take chapters down that are still loaded here.
      final known = count != null && of != null && of >= count && of > 0;
      final share = known
          ? count / of
          : (count ?? 0) > 0
          ? 1.0
          : lookingUp
          ? null
          : 0.0;
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(name, style: theme.textTheme.bodyMedium),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ExcludeSemantics(
              child: LinearProgressIndicator(
                minHeight: 10,
                borderRadius: BorderRadius.circular(5),
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                value: share,
              ),
            ),
          ),
          Text.rich(
            key: key,
            TextSpan(
              children: [
                TextSpan(
                  text: count == null ? '–' : '$count',
                  style: theme.textTheme.titleMedium,
                ),
                if (known) TextSpan(text: ' of $of'),
              ],
            ),
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            row(
              'Read',
              read,
              readAsIs ? loaded : translated,
              key: const Key('stat-read'),
            ),
            if (!readAsIs)
              row(
                'Translated',
                translated,
                loaded,
                key: const Key('stat-translated'),
              ),
            row('Loaded', loaded, total, key: const Key('stat-loaded')),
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

/// Opens the library chat with [book] attached to the open chat's next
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

class _BookMenu extends StatelessWidget {
  const _BookMenu({
    required this.book,
    required this.webNovel,
    required this.onRefresh,
    required this.inPane,
    required this.canExport,
    required this.onAsk,
    this.novel,
  });

  final Book book;

  /// Whether any of its text is translated.
  final bool canExport;
  final bool inPane;
  final bool webNovel;
  final SyosetuNovelRef? novel;
  final Future<void> Function() onRefresh;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    // The novel's page on its site, kept at import (or known from its file).
    final original = book.sourceUrl ?? novel?.indexUri().toString();
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Book options',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (webNovel)
          PopupMenuItem(
            value: onRefresh,
            child: const Text('Check for new chapters'),
          ),
        if (original != null)
          PopupMenuItem(
            key: const Key('book-open-original'),
            value: () => openInBrowser(context, original),
            child: const Text('Open original page'),
          ),
        PopupMenuItem(
          key: const Key('book-add-to-search'),
          value: onAsk,
          child: const Text('Ask in the library chat'),
        ),
        if (canExport)
          PopupMenuItem(
            key: const Key('book-export'),
            value: () => showExportDialog(context, book.id),
            child: const Text('Export…'),
          ),
        PopupMenuItem(
          key: const Key('book-settings'),
          value: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  BookSettingsScreen(bookId: book.id, inPane: inPane),
            ),
          ),
          child: const Text('Book settings'),
        ),
      ],
    );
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
