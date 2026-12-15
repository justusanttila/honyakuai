import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/novel_search.dart';

/// The icon of a "Find a novel" button: a small spinner while the search
/// chat is writing a reply (it keeps going after the chat is closed), the
/// search icon otherwise.
///
/// Watches only [NovelSearch.busy], so the button's screen doesn't rebuild
/// on every streamed step of the reply.
class FindNovelIcon extends ConsumerWidget {
  const FindNovelIcon({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(novelSearchProvider.select((s) => s.busy));
    if (!busy) return const Icon(Icons.travel_explore);
    final size = IconTheme.of(context).size ?? 18;
    return Tooltip(
      message: 'Writing a reply…',
      child: SizedBox.square(
        key: const Key('find-novel-busy'),
        dimension: size,
        child: Padding(
          padding: EdgeInsets.all(size / 9),
          child: const CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}
