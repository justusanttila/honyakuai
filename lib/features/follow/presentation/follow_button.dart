import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../domain/followed_novel.dart';
import 'follow_provider.dart';

/// Follow on a web novel's page: its site is checked for new chapters, and
/// the library and a notification say when there are some.
class FollowButton extends ConsumerStatefulWidget {
  const FollowButton({super.key, required this.book});

  final Book book;

  @override
  ConsumerState<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends ConsumerState<FollowButton> {
  bool _busy = false;

  Future<void> _toggle(bool follow) async {
    if (_busy) return;
    setState(() => _busy = true);
    final snacks = Snacks.of(context);
    try {
      final outcome = await ref
          .read(followProvider.notifier)
          .setFollowed(widget.book.id, follow);
      if (outcome == FollowOutcome.hidden) {
        snacks.warning(
          'This novel can\'t be followed: its author hides it from search, so '
          'the site doesn\'t say when it gets new chapters.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final following = widget.book.followedAt != null;
    final hidden =
        following &&
        ref.watch(
          followProvider.select((s) => s.hidden.contains(widget.book.id)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        FilterChip(
          key: const Key('book-follow'),
          avatar: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  following
                      ? Icons.notifications_active
                      : Icons.notifications_none,
                  size: 18,
                ),
          showCheckmark: false,
          label: Text(following ? 'Following' : 'Follow'),
          tooltip: following
              ? 'Stop checking for new chapters'
              : 'Check for new chapters, and tell me when there are some',
          selected: following,
          onSelected: _busy ? null : _toggle,
        ),
        if (hidden)
          Text(
            'The site no longer answers for this novel, so new chapters '
            'can\'t be seen. Its author may have hidden or deleted it.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
      ],
    );
  }
}

/// "3 new" on a followed book in the library, until the book is opened.
class NewChaptersBadge extends StatelessWidget {
  const NewChaptersBadge({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final count = newChaptersOf(book);
    if (count == 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      key: ValueKey('new-chapters-${book.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$count new',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimary,
        ),
      ),
    );
  }
}
