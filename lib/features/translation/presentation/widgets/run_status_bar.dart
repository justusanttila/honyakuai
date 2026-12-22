import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/navigation/top_page.dart';
import '../../../books/presentation/book_details_jobs.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state.dart';
import '../providers/translation_state_provider.dart';
import 'progress_indicator_widget.dart' show formatCharacters;

/// Whether the running book's own Translate tab is on screen (as the tab or
/// in the side pane). Its run panel shows the run in full there, so the
/// bottom bar steps aside.
final translatePanelShownProvider = StateProvider<bool>((ref) => false);

/// How many books wait in the queue behind the running one.
final queuedBooksProvider = Provider<int>(
  (ref) => ref.watch(
    translationQueueProvider.select((queue) => queue.waiting.length),
  ),
);

/// Whether the app's bottom run bar shows over a page named [topPage].
///
/// It shows everywhere while a book is translated, except in the reader
/// (which shows it in its own bars), on the running book's Translate tab,
/// and while the keyboard is up.
bool runBarShows({
  required ActiveRun? run,
  required String? topPage,
  required bool translatePanelShown,
  required bool keyboardUp,
}) {
  if (run == null || keyboardUp) return false;
  if (topPage != null && topPage.startsWith(BookRoutes.read(''))) return false;
  if (translatePanelShown && topPage == BookRoutes.work(run.bookId)) {
    return false;
  }
  return true;
}

/// Whether the bar for book details being translated shows over a page
/// named [topPage]: everywhere but in the reader and over the keyboard. The
/// book's own page says it too, but further down.
bool detailsBarShows({
  required List<BookDetailsJob> jobs,
  required String? topPage,
  required bool keyboardUp,
}) =>
    !keyboardUp &&
    jobs.any((job) => job.busy) &&
    !(topPage != null && topPage.startsWith(BookRoutes.read('')));

/// Puts the bottom run bar under every page of the app. Used as
/// [MaterialApp.builder], so it sits outside the navigator and stays put
/// while pages come and go.
class RunBarHost extends ConsumerWidget {
  const RunBarHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<String?>(
      valueListenable: appTopPage.topPage,
      builder: (context, topPage, _) {
        final media = MediaQuery.of(context);
        final shows = runBarShows(
          run: ref.watch(activeRunProvider),
          topPage: topPage,
          translatePanelShown: ref.watch(translatePanelShownProvider),
          keyboardUp: media.viewInsets.bottom > 0,
        );
        final showsDetails = detailsBarShows(
          jobs: ref.watch(bookDetailsJobsProvider),
          topPage: topPage,
          keyboardUp: media.viewInsets.bottom > 0,
        );
        // The tree keeps its shape either way, so the navigator is never
        // rebuilt from scratch.
        return Column(
          children: [
            Expanded(
              // The bar takes the space of the system's navigation bar, so
              // pages above it have nothing to keep clear at the bottom.
              child: MediaQuery(
                data: shows || showsDetails
                    ? media.removePadding(removeBottom: true)
                    : media,
                child: child,
              ),
            ),
            if (shows || showsDetails)
              Material(
                elevation: 8,
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showsDetails) const DetailsStatusBar(),
                      if (shows) const RunStatusBar(onOpen: _openRun),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static void _openRun(String bookId) {
    final context = appNavigatorKey.currentContext;
    if (context == null) return;
    BookRoutes.openWork(context, bookId);
  }
}

/// Which book's details are being translated and what the model is doing,
/// over a thin progress line, with how many books' details wait behind it.
/// Tapping it opens the book's page.
class DetailsStatusBar extends ConsumerWidget {
  const DetailsStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = [
      for (final job in ref.watch(bookDetailsJobsProvider))
        if (job.busy) job,
    ];
    if (busy.isEmpty) return const SizedBox.shrink();
    final job = busy.first;
    final theme = Theme.of(context);
    final heading = 'Translating the details of ${job.title}';
    final books = {for (final job in busy) job.bookId}.length;
    final detail = [
      job.activity,
      if (books > 1) '${books - 1} queued',
    ].join(' · ');
    return Semantics(
      button: true,
      label: '$heading. $detail. Opens the book.',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('details-status-bar'),
        onTap: () {
          final context = appNavigatorKey.currentContext;
          if (context != null) BookRoutes.openPage(context, job.bookId);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small summary of the running translation: its book, how far it is and
/// what the model is doing, over a thin progress line. Tapping it opens the
/// running book's Translate tab through [onOpen]. It has no buttons; those
/// are on the Translate tab.
class RunStatusBar extends ConsumerWidget {
  const RunStatusBar({
    super.key,
    required this.onOpen,
    this.foreground,
    this.muted,
  });

  final void Function(String bookId) onOpen;

  /// Text colours, for places with their own colours such as the reader.
  final Color? foreground;
  final Color? muted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeRunProvider);
    if (run == null) return const SizedBox.shrink();
    final state = ref.watch(translationStateProvider);
    final activity = ref.watch(generationActivityProvider);
    final waiting = ref.watch(queuedBooksProvider);
    final theme = Theme.of(context);
    final title = run.title ?? 'a book';

    double? progress;
    final details = <String>[];
    state.maybeWhen(
      translating: (done, total, _, percent, _) {
        progress = (percent / 100).clamp(0.0, 1.0);
        details.add('$done of $total batches · ${percent.floor()}%');
      },
      loading: (message) => details.add(message),
      orElse: () => details.add('Preparing…'),
    );
    final doing = switch (activity?.phase) {
      null => null,
      GenerationPhase.waiting => 'Waiting for the model',
      GenerationPhase.thinking => 'Thinking',
      GenerationPhase.writing =>
        activity!.characters > 0
            ? 'Writing ${formatCharacters(activity.characters)}'
            : 'Writing',
    };
    if (doing != null) details.add(doing);
    if (waiting > 0) details.add('$waiting queued');

    final heading = 'Translating $title';
    final detail = details.join(' · ');
    return Semantics(
      button: true,
      label: '$heading. $detail. Opens the Translate tab.',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('run-status-bar'),
        onTap: () => onOpen(run.bookId),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(value: progress, minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          heading,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: foreground,
                          ),
                        ),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted ?? theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: muted ?? theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
