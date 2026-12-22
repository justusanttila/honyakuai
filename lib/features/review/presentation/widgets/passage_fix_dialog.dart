import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../domain/passage_retranslator.dart';
import '../review_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// Translates flagged paragraphs again: asks which kinds of flags to use
/// (unless [aliases] names the paragraphs), runs with a progress dialog
/// and reports the result. [onlyChapter] limits it
/// to the chapter at that index. [first] says so when the paragraphs have
/// no translation yet.
Future<void> translatePassagesAgain(
  BuildContext context,
  WidgetRef ref,
  String bookId, {
  int? onlyChapter,
  Set<String>? aliases,
  Set<String>? kinds,
  bool first = false,
}) async {
  final snacks = Snacks.of(context);
  final ai = ref.read(aiServiceProvider);
  if (ai == null) {
    snacks.warning('Choose a model in Settings first.');
    return;
  }
  final repository = ref.read(reviewRepositoryProvider);
  final chapters = await repository.openChapters(bookId);
  if (!context.mounted) return;

  var chosen = kinds ?? PassageFlagKind.all;
  if (aliases == null && kinds == null) {
    final counts = flaggedCounts(chapters, onlyChapter: onlyChapter);
    if (counts.isEmpty) {
      snacks.info('No flagged passages to translate again.');
      return;
    }
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _KindsDialog(
        counts: counts,
        title: onlyChapter == null
            ? 'Translate flagged passages again'
            : 'Translate flagged passages of chapter ${onlyChapter + 1} again',
      ),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    chosen = picked;
  }

  final targets = flaggedPassages(
    chapters,
    kinds: chosen,
    onlyChapter: onlyChapter,
    aliases: aliases,
  );
  if (targets.isEmpty) {
    snacks.info('No flagged passages to translate again.');
    return;
  }

  final retranslator = PassageRetranslator(
    repository: repository,
    bookId: bookId,
    model: passageModelFor(ai),
  );
  final database = ref.read(databaseProvider);
  final projectId = ref.read(currentProjectIdProvider);
  final result = await showDialog<PassageFixResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(
      total: targets.length,
      title: first ? 'Translating' : 'Translating again',
      run: (cancelToken, onProgress) => retranslator.run(
        targets,
        glossary: () => loadGlossary(database, projectId),
        cancelToken: cancelToken,
        onProgress: onProgress,
      ),
    ),
  );
  if (result == null) return;
  snacks.info(
    result.summary(again: !first),
    duration: const Duration(seconds: 8),
  );
}

class _KindsDialog extends StatefulWidget {
  const _KindsDialog({required this.counts, required this.title});

  final Map<String, int> counts;
  final String title;

  @override
  State<_KindsDialog> createState() => _KindsDialogState();
}

class _KindsDialogState extends State<_KindsDialog> {
  // Glossary flags are off by default: they are often fine as they are.
  late final Set<String> _picked = {
    for (final kind in widget.counts.keys)
      if (kind != PassageFlagKind.glossary || widget.counts.length == 1) kind,
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Only these paragraphs are translated again. It can be '
              'undone.',
            ),
            const SizedBox(height: 8),
            for (final kind in PassageFlagKind.all)
              if (widget.counts.containsKey(kind))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _picked.contains(kind),
                  title: Text(PassageFlagKind.label(kind)),
                  subtitle: Text(
                    widget.counts[kind] == 1
                        ? '1 paragraph'
                        : '${widget.counts[kind]} paragraphs',
                  ),
                  onChanged: (on) => setState(
                    () => on == true ? _picked.add(kind) : _picked.remove(kind),
                  ),
                ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, _picked),
          child: const Text('Translate again'),
        ),
      ],
    );
  }
}

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({
    required this.total,
    required this.title,
    required this.run,
  });

  final int total;
  final String title;
  final Future<PassageFixResult> Function(
    CancelToken cancelToken,
    void Function(int done, int total) onProgress,
  )
  run;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  final _cancel = CancelToken();
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    PassageFixResult result;
    try {
      result = await widget.run(_cancel, (done, _) {
        if (mounted) setState(() => _done = done);
      });
    } catch (e) {
      result = PassageFixResult()..failures.add('$e');
    }
    if (mounted) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: widget.total == 0 || _done == 0
                  ? null
                  : _done / widget.total,
            ),
            const SizedBox(height: 12),
            Text('$_done of ${widget.total} passages'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _cancel.isCancelled
              ? null
              : () => setState(() => _cancel.cancel()),
          child: const Text('Stop'),
        ),
      ],
    );
  }
}
