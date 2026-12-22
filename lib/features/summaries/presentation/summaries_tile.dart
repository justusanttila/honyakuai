import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/language/language_profile.dart';
import '../../../core/language/languages.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../domain/summary_maker.dart';
import '../domain/summary_text.dart';
import 'summary_job.dart';

/// Book settings' line about the chapters' summaries: how many there are,
/// and a tap makes the missing ones. Nothing shows for a book with no
/// translated chapter.
class SummariesTile extends ConsumerWidget {
  const SummariesTile({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(summaryCountsProvider(bookId)).value;
    if (counts == null || counts.translated == 0) {
      return const SizedBox.shrink();
    }
    final job = ref.watch(summaryJobProvider(bookId));
    final missing = counts.translated - counts.summarized;
    return ListTile(
      key: const Key('book-summaries'),
      leading: const Icon(Icons.short_text),
      title: const Text('Chapter summaries'),
      subtitle: Text(
        job.running
            ? 'Making them: ${job.done} of ${job.total} chapters. Tap to stop.'
            : [
                '${counts.summarized} of ${counts.translated} translated '
                    'chapters',
                if (missing > 0) job.problem ?? 'Tap to make the missing ones',
              ].join('. '),
      ),
      trailing: job.running
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: job.running
          ? () => ref.read(summaryJobProvider(bookId).notifier).stop()
          : missing > 0
          ? () => _make(context, ref, missing, counts.characters)
          : null,
    );
  }

  Future<void> _make(
    BuildContext context,
    WidgetRef ref,
    int missing,
    int characters,
  ) async {
    if (ref.read(aiServiceProvider) == null) {
      Snacks.of(context).warning('Choose a model in Settings first.');
      return;
    }
    final tokens = SummaryMaker.tokensFor(
      characters,
      LanguagePair.of(Languages.japanese, ref.read(targetLanguageProvider)),
    );
    // A chapter has a line at least, of about 25 tokens.
    final lines = SummaryText.linesFor(tokens);
    final written = (lines < missing ? missing : lines) * 25;
    final job = ref.read(summaryJobProvider(bookId).notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Make $missing summar${missing == 1 ? 'y' : 'ies'}?'),
        content: Text(
          'The AI reads the finished translation of '
          '${missing == 1 ? 'the chapter' : 'these chapters'}, about '
          '${_rounded(tokens)} tokens, and writes about ${_rounded(written)}, '
          'plus any thinking. The assistant uses summaries to find what '
          'happened earlier in the book.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Make them'),
          ),
        ],
      ),
    );
    if (ok == true) await job.start();
  }

  static String _rounded(int tokens) =>
      tokens < 1000 ? '$tokens' : '${(tokens / 1000).round()}k';
}
