import 'dart:math' as math;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../domain/book_details_service.dart';
import 'book_providers.dart';

/// How far into a book the reader is, for its page and the library: out of
/// every chapter of the novel, translated or loaded or not.
class ReadProgress {
  const ReadProgress._(this.read, this.chapters);

  /// The progress in [book], followed as it is read and its chapters come.
  factory ReadProgress.watch(WidgetRef ref, Book book) {
    final stored = ref.watch(
      chapterCountsProvider.select(
        (counts) => counts.value?[book.id]?.stored ?? 0,
      ),
    );
    // A novel imported from a later chapter: the reader is past those
    // before it.
    final before = book.isWebNovel
        ? ref.watch(chapterNumberOffsetProvider(book.id))
        : 0;
    final read = book.chaptersRead;
    // A site can take chapters down that are still loaded here.
    final chapters = math.max(book.totalChapters ?? 0, before + stored);
    return ReadProgress._(
      read == null ? 0 : math.min(before + read, chapters),
      chapters,
    );
  }

  final int read;

  /// Every chapter the novel has; 0 while not known.
  final int chapters;

  double get share => chapters == 0 ? 0 : read / chapters;

  /// "3 of 40 read"; null while nothing is known of the chapters.
  String? get label => chapters == 0 ? null : '$read of $chapters read';
}

/// The book page's bar: how far into the whole novel the reader is.
class ReadProgressCard extends ConsumerWidget {
  const ReadProgressCard({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ReadProgress.watch(ref, book);
    return _ProgressCard(
      rows: [(name: 'Read', count: progress.read, of: progress.chapters)],
    );
  }
}

/// The Translate tab's bars: how many of the loaded chapters are
/// translated, and how many of the site's are loaded.
class TranslationProgressCard extends ConsumerWidget {
  const TranslationProgressCard({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(chapterCountsProvider).value;
    final counts = all?[bookId];
    // A book with nothing loaded has no counts of its own.
    final loaded = all == null ? null : counts?.stored ?? 0;
    // How many chapters the site has; null for a book file.
    final total = ref.watch(
      bookProvider(bookId).select((book) => book.value?.totalChapters),
    );
    return _ProgressCard(
      rows: [
        (name: 'Translated', count: counts?.translated ?? 0, of: loaded),
        (name: 'Loaded', count: loaded, of: total),
      ],
    );
  }
}

/// A bar for each of [rows], with its count beside it.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.rows});

  final List<({String name, int? count, int? of})> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    TableRow row(String name, int? count, int? of) {
      // A site can take chapters down that are still loaded here.
      final known = count != null && of != null && of >= count && of > 0;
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
                value: known
                    ? count / of
                    : (count ?? 0) > 0
                    ? 1
                    : 0,
              ),
            ),
          ),
          Text.rich(
            key: Key('stat-${name.toLowerCase()}'),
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
          children: [for (final r in rows) row(r.name, r.count, r.of)],
        ),
      ),
    );
  }
}
