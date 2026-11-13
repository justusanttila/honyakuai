import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'review_providers.dart';
import 'widgets/batch_list_panel.dart';
import 'widgets/batch_review_view.dart';
import 'widgets/editor_chat_panel.dart';

/// Review and edit the open book: batches on the left, the chosen batch in
/// the middle, the editing assistant on the right. On narrow windows the
/// batch list becomes a dropdown and the assistant a bottom sheet.
class ReviewView extends ConsumerWidget {
  const ReviewView({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batchesAsync = ref.watch(reviewBatchesProvider(bookId));
    final selected = ref.watch(selectedReviewBatchProvider(bookId));
    final panelOpen = ref.watch(editorPanelOpenProvider);

    return batchesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load the batches: $e')),
      data: (batches) {
        if (batches.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nothing to review yet. Translate some chapters first.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final current =
            batches.where((b) => b.batchIndex == selected).firstOrNull ??
            batches.where(needsAttention).firstOrNull ??
            batches.first;

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1100;
            final medium = constraints.maxWidth >= 760;
            final review = BatchReviewView(
              key: ValueKey(current.batchIndex),
              bookId: bookId,
              batch: current,
            );

            if (!medium) {
              return Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: current.batchIndex,
                          items: [
                            for (final b in batches)
                              DropdownMenuItem(
                                value: b.batchIndex,
                                child: Text(
                                  '${needsAttention(b) ? '● ' : ''}${b.label}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => ref
                              .read(selectedReviewBatchProvider(bookId).notifier)
                              .state = v,
                        ),
                      ),
                      Expanded(child: review),
                    ],
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: FloatingActionButton.extended(
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Assistant'),
                      onPressed: () => _openSheet(context),
                    ),
                  ),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 280,
                  child: BatchListPanel(bookId: bookId, batches: batches),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: review),
                if (panelOpen && wide) ...[
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 420,
                    child: EditorChatPanel(
                      bookId: bookId,
                      onClose: () =>
                          ref.read(editorPanelOpenProvider.notifier).state = false,
                    ),
                  ),
                ] else
                  _AssistantRail(
                    onOpen: () => wide
                        ? ref.read(editorPanelOpenProvider.notifier).state = true
                        : _openSheet(context),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // The padding lifts the sheet above a phone's on-screen keyboard.
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: EditorChatPanel(
            bookId: bookId,
            onClose: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }
}

class _AssistantRail extends StatelessWidget {
  const _AssistantRail({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 8),
          IconButton(
            tooltip: 'Open the assistant',
            icon: const Icon(Icons.auto_awesome),
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}
