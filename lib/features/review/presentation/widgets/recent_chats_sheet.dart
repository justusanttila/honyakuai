import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../review_providers.dart';

/// Lists the book's recent chats with the assistant: tap one to go on with
/// it, or delete it.
Future<void> showRecentChats(BuildContext context, String bookId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _RecentChats(bookId: bookId),
    );

class _RecentChats extends ConsumerWidget {
  const _RecentChats({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chat = ref.watch(editorChatProvider(bookId));
    final recent = ref.watch(recentChatsProvider(bookId));
    // The open chat has to stay while the assistant works in it.
    final busy = chat == null || chat.busy;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Recent chats', style: theme.textTheme.titleMedium),
            ),
            if (recent.hasError)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Could not read the chats.'),
              )
            else if (recent.value?.isEmpty ?? false)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No chats about this book yet.'),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in recent.value ?? const <RecentChat>[])
                    ListTile(
                      key: ValueKey('recent-chat-${c.id}'),
                      selected: c.id == chat?.sessionId,
                      title: Text(
                        c.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_when(context, c.updatedAt)}'
                        '${c.waits ? ' · waiting for your approval' : ''}',
                      ),
                      onTap: busy
                          ? null
                          : () {
                              Navigator.of(context).pop();
                              chat.open(c.id);
                            },
                      trailing: IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline),
                        onPressed:
                            chat == null || busy && c.id == chat.sessionId
                            ? null
                            : () async {
                                if (await _sure(context, c.title)) {
                                  await chat.delete(c.id);
                                }
                              },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// The time for a chat of today, the date for an older one.
  static String _when(BuildContext context, DateTime at) {
    final local = at.toLocal();
    final localizations = MaterialLocalizations.of(context);
    return DateUtils.isSameDay(local, DateTime.now())
        ? 'Today, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}'
        : localizations.formatMediumDate(local);
  }

  static Future<bool> _sure(BuildContext context, String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete this chat?'),
          content: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
}
