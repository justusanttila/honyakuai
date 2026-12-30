import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import 'book_providers.dart';

/// A book's chapter counts, as [chapterCountsProvider] has them.
typedef BookCounts = ({int stored, int translated, int read});

/// How much of a book is read, for its page and the library. Read is out of
/// the chapters there are to read: the translated ones, or the loaded ones
/// of a book read as is.
class ReadProgress {
  const ReadProgress._(this.read, this.readable, this.inAll);

  factory ReadProgress.of(Book book, BookCounts? counts) {
    final stored = counts?.stored ?? 0;
    final readable = book.readAsIs ? stored : counts?.translated ?? 0;
    // A site can take chapters down that are still loaded here.
    final total = book.totalChapters ?? stored;
    return ReadProgress._(
      counts?.read ?? 0,
      readable,
      total > stored ? total : stored,
    );
  }

  final int read;
  final int readable;

  /// Every chapter the book has, loaded or not; 0 while not known.
  final int inAll;

  double get share => readable == 0 ? 0 : (read / readable).clamp(0.0, 1.0);

  /// "3 of 12 read", with how long the whole book is when there is more to
  /// come, so a book read as far as it is translated doesn't look finished.
  /// Null while nothing is known of its chapters.
  String? get label {
    if (inAll == 0) return null;
    if (readable == 0) return '$_all, none translated yet';
    return ['$read of $readable read', ?length].join(' · ');
  }

  /// "40 chapters in all", when that is more than there is to read.
  String? get length => inAll > readable ? '$_all in all' : null;

  String get _all => inAll == 1 ? '1 chapter' : '$inAll chapters';
}

/// The book page's bar: how many of the chapters there are to read are
/// read, and how long the whole book is.
class ReadProgressCard extends StatelessWidget {
  const ReadProgressCard({super.key, required this.progress});

  final ReadProgress progress;

  @override
  Widget build(BuildContext context) => _ProgressCard(
    rows: [(name: 'Read', count: progress.read, of: progress.readable)],
    note: progress.length,
  );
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
  const _ProgressCard({required this.rows, this.note});

  final List<({String name, int? count, int? of})> rows;

  /// A line under the bars.
  final String? note;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
                2: IntrinsicColumnWidth(),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [for (final r in rows) row(r.name, r.count, r.of)],
            ),
            if (note case final note?)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  note,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
