import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/translation_providers.dart';
import '../../../core/utils/open_link.dart';
import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import '../../input/domain/input_style_registry.dart';
import '../../input/domain/syosetu_html_parser.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../projects/presentation/project_controller.dart';
import '../../reader/domain/reader_document.dart';
import '../../reader/presentation/reader_providers.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/novel_search.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/widgets/chapter_selection/chapter_selection_loader.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import '../../translation/presentation/widgets/syosetu_import_dialog.dart';
import '../../translation/presentation/widgets/web_novel_import_bar.dart';
import '../data/book_image_store.dart';
import '../domain/book_details_service.dart';
import 'book_cover.dart';
import 'book_navigation.dart';
import 'book_providers.dart';

/// A book's page: what the story is, how much of it is loaded and
/// translated, and the way back into reading it or working on it.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen({super.key, required this.bookId});

  final String bookId;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  bool _lookingUp = false;
  bool _translating = false;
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
      final parsed = await SyosetuHtmlParser().parse(path);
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(databaseProvider);
      final before = (await db.booksDao.getBook(widget.bookId))?.totalChapters;
      final found = await ref
          .read(bookDetailsServiceProvider)
          .refresh(widget.bookId);
      if (quiet) return;
      if (!found) {
        messenger.showSnackBar(
          const SnackBar(content: Text('The site did not answer. Try later.')),
        );
        return;
      }
      final after = (await db.booksDao.getBook(widget.bookId))?.totalChapters;
      messenger.showSnackBar(
        SnackBar(content: Text(refreshSummary(before: before, after: after))),
      );
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  Future<void> _translateDetails() async {
    final ai = ref.read(aiServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    if (ai == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Choose a model in Settings first.')),
      );
      return;
    }
    setState(() => _translating = true);
    try {
      await ref.read(bookDetailsServiceProvider).translate(widget.bookId, ai);
      if (mounted) setState(() => _showOriginal = false);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not translate the details: $e')),
      );
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(bookProvider(widget.bookId)).valueOrNull;
    if (book == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ref.watch(bookProvider(widget.bookId)).isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Center(child: Text('This book is no longer stored.')),
      );
    }
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).valueOrNull?[book.id];
    final running =
        ref.watch(activeRunProvider.select((run) => run?.bookId)) == book.id;
    final novel = book.isWebNovel
        ? ref.watch(syosetuNovelOfBookProvider(book.epubPath)).valueOrNull
        : null;
    final position = ref.watch(readerPositionProvider(book.id));
    final canRead =
        ref.watch(hasTranslatedChaptersProvider(book.id)).valueOrNull ?? false;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    // A series of several books is named on the page; a series of one is
    // the book itself.
    final seriesBooks = (ref.watch(allBooksProvider).valueOrNull ?? const [])
        .where((b) => b.projectId == book.projectId)
        .length;
    final series = seriesBooks > 1
        ? (ref.watch(projectsProvider).valueOrNull ?? const [])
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
              .valueOrNull;
    final loadedUpTo = range?.last ?? stored;
    final more = total != null && loadedUpTo != null && total > loadedUpTo
        ? total - loadedUpTo
        : 0;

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
                  if (running) const _Pill('Translating now'),
                ],
              ),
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
    );

    final chapterLabel = _chapterLabel(position);
    final readButton = FilledButton.icon(
      key: const Key('book-read'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: canRead ? () => BookRoutes.openReader(context, book.id) : null,
      icon: const Icon(Icons.chrome_reader_mode_outlined),
      label: Text(position == null ? 'Start reading' : 'Continue reading'),
    );

    // A download of this book's chapters that is still going.
    final loading = ref.watch(
      webNovelImportsProvider.select(
        (jobs) => jobs
            .where((j) => j.running && j.targetBookId == book.id)
            .firstOrNull,
      ),
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          key: const Key('book-translate'),
          onPressed: () => BookRoutes.openWork(context, book.id),
          icon: const Icon(Icons.translate),
          label: const Text('Translate'),
        ),
        FilledButton.tonalIcon(
          key: const Key('book-review'),
          onPressed: () => BookRoutes.openWork(context, book.id, tab: 1),
          icon: const Icon(Icons.rate_review_outlined),
          label: const Text('Review'),
        ),
        if (novel != null && loading != null)
          OutlinedButton.icon(
            key: const Key('book-loading-chapters'),
            onPressed: () => showWebNovelImport(context, loading),
            icon: const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            label: Text('Loading chapters · ${loading.shortProgress}'),
          )
        else if (novel != null)
          OutlinedButton.icon(
            onPressed: running
                ? null
                : () => showSyosetuImportDialog(
                    context,
                    initialInput: novel.toString(),
                    bookTitle: book.shownTitle,
                  ),
            icon: const Icon(Icons.download),
            label: Text(
              more > 0
                  ? 'Load more chapters ($more new)'
                  : 'Load more chapters',
            ),
          ),
        OutlinedButton.icon(
          onPressed: stored == null || translated >= stored
              ? null
              : () => _queue(book),
          icon: const Icon(Icons.queue_outlined),
          label: const Text('Queue untranslated'),
        ),
      ],
    );

    final about = <Widget>[
      if ((synopsis ?? '').trim().isNotEmpty || tags.isNotEmpty)
        Row(
          children: [
            Expanded(child: Text('About', style: theme.textTheme.titleMedium)),
            if (hasTranslatedDetails)
              TextButton(
                onPressed: () => setState(() => _showOriginal = !_showOriginal),
                child: Text(_showOriginal ? 'Show English' : 'Show Japanese'),
              ),
          ],
        ),
      if ((synopsis ?? '').trim().isNotEmpty)
        _Synopsis(text: synopsis!.trim()),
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
      if (book.detailsNeedTranslation) ...[
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _translating ? null : _translateDetails,
            icon: _translating
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome, size: 18),
            label: const Text('Translate synopsis and tags'),
          ),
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
                    stats,
                    const SizedBox(height: 20),
                    readButton,
                    if (chapterLabel != null || !canRead)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          canRead
                              ? chapterLabel!
                              : 'Translate some chapters to start reading.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    actions,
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

  /// "Chapter 12: The title" for the place the reader was left at.
  String? _chapterLabel(ReaderPosition? position) {
    if (position == null) return null;
    final id = chapterIdOfKey(position.chapterKey);
    if (id == null) return null;
    final chapter = ref.watch(_chapterProvider(id)).valueOrNull;
    if (chapter == null) return null;
    final title = chapter.translatedTitle.isNotEmpty
        ? chapter.translatedTitle
        : chapter.title;
    return title.isEmpty
        ? 'At chapter ${chapter.chapterIndex + 1}'
        : 'At chapter ${chapter.chapterIndex + 1}: $title';
  }

  Future<void> _queue(Book book) async {
    await ref.read(translationQueueProvider.notifier).add(bookId: book.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Queued the untranslated chapters of "${book.shownTitle}".',
        ),
      ),
    );
  }
}

final _chapterProvider = FutureProvider.autoDispose.family<Chapter?, int>(
  (ref, id) => ref.watch(databaseProvider).chaptersDao.getChapter(id),
);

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

/// Chapters on the site, loaded into the app, and translated.
class _ChapterStats extends StatelessWidget {
  const _ChapterStats({
    required this.total,
    required this.stored,
    required this.translated,
    required this.lookingUp,
  });

  final int? total;
  final int? stored;
  final int translated;
  final bool lookingUp;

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
                    : (translated / of).clamp(0.0, 1.0),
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
        '($after now). Load more chapters to get them.';
  }
  return 'Checked the site: $after chapters, nothing new.';
}

class _BookMenu extends ConsumerWidget {
  const _BookMenu({
    required this.book,
    required this.running,
    required this.webNovel,
    required this.onRefresh,
    this.novel,
  });

  final Book book;
  final bool running;
  final bool webNovel;
  final SyosetuNovelRef? novel;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider).valueOrNull ?? const [];
    final others = [
      for (final p in projects)
        if (p.id != book.projectId) p,
    ];
    final controller = ref.read(projectControllerProvider);
    // The only book of its series has a series of its own already.
    final alone =
        (ref.watch(allBooksProvider).valueOrNull ?? const [])
            .where((b) => b.projectId == book.projectId)
            .length <=
        1;
    // The novel's page on its site, kept at import (or known from its file).
    final original = book.sourceUrl ?? novel?.indexUri().toString();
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
        } else if (action == 'title') {
          await editBookTitle(context, ref, book);
        } else if (action == 'cover') {
          await showCoverSheet(context, ref, book);
        } else if (action == 'search') {
          await searchFromBook(context, ref, book, novel);
        } else if (action == 'refresh') {
          await onRefresh();
        } else if (action == 'original' && original != null) {
          await openInBrowser(context, original);
        } else if (action == 'locate') {
          await _locate(context, ref);
        } else if (action == 'delete') {
          final ok = await confirmDelete(
            context,
            title: 'Delete "${book.shownTitle}"?',
            message:
                'This deletes the stored text, translation and chat of '
                'this book. The series\' glossary and the file itself stay.',
          );
          if (!ok) return;
          await controller.deleteBook(book);
          ref.invalidate(translatedChaptersProvider(book.id));
          ref.invalidate(translatedBatchesProvider(book.id));
          if (context.mounted) Navigator.of(context).maybePop();
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'title', child: Text('Edit title…')),
        const PopupMenuItem(
          key: Key('book-set-cover'),
          value: 'cover',
          child: Text('Set cover…'),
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
      title: const Text('Move to'),
      children: [
        if (newSeries)
          SimpleDialogOption(
            key: const Key('move-new-series'),
            onPressed: () => Navigator.of(context).pop('new'),
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.add),
              title: Text('A new series of its own'),
              subtitle: Text('With a copy of this series\' glossary'),
            ),
          ),
        for (final project in series)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(project),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.collections_bookmark_outlined),
              title: Text(project.name),
            ),
          ),
      ],
    ),
  );

  Future<void> _locate(BuildContext context, WidgetRef ref) async {
    final String? path;
    try {
      path = await pickFileWithExtensions([
        for (final parser in InputStyleRegistry.all)
          for (final e in parser.supportedExtensions) e.replaceAll('.', ''),
      ], keepIn: 'books');
    } on WrongFileTypeException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    if (path == null) return;
    try {
      await ref.read(projectControllerProvider).locate(book, path);
      ref.invalidate(bookFileExistsProvider);
    } on ArgumentError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${e.message}')));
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
