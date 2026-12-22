import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/open_link.dart';
import '../domain/english_release.dart';

/// "Official English: J-Novel Club" or "Fan translation" for the novel with
/// the Japanese [title], linking to its page on MangaUpdates. Nothing when
/// none is known.
class EnglishReleaseLink extends ConsumerWidget {
  const EnglishReleaseLink({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(englishReleaseProvider(title)).value;
    if (release == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'From MangaUpdates',
        child: InkWell(
          key: const Key('english-release'),
          borderRadius: BorderRadius.circular(4),
          onTap: () => openInBrowser(context, release.url),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.translate, size: 14, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${release.label} · MangaUpdates',
                    style: theme.textTheme.bodySmall?.copyWith(color: color),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.open_in_new, size: 12, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
