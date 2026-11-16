import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../domain/passage_retranslator.dart';
import '../review_providers.dart';

/// Translates flagged paragraphs again: asks which kinds of flags to use
/// (unless [aliases] names the paragraphs), runs with a progress dialog
/// and reports the result. [onlyBatch] limits it to one batch.
Future<void> translatePassagesAgain(
  BuildContext context,
  WidgetRef ref,
  String bookId, {
  int? onlyBatch,
  Set<String>? aliases,
  Set<String>? kinds,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ai = ref.read(aiServiceProvider);
  if (ai == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Choose a model in Settings first.')),
    );
    return;
  }
  final repository = ref.read(reviewRepositoryProvider);
  final batches = await repository.batches(bookId);
  if (!context.mounted) return;

  var chosen = kinds ?? PassageFlagKind.all;
  if (aliases == null && kinds == null) {
    final counts = flaggedCounts(batches, onlyBatch: onlyBatch);
    if (counts.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No flagged passages to translate again.'),
        ),
      );
      return;
    }
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _KindsDialog(
        counts: counts,
        title: onlyBatch == null
            ? 'Translate flagged passages again'
            : 'Translate flagged passages of batch $onlyBatch again',
      ),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    chosen = picked;
  }

  final targets = flaggedPassages(
    batches,
    kinds: chosen,
    onlyBatch: onlyBatch,
    aliases: aliases,
  );
  if (targets.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No flagged passages to translate again.')),
    );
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
      run: (cancelToken, onProgress) => retranslator.run(
        targets,
        glossary: () => loadGlossary(database, projectId),
        cancelToken: cancelToken,
        onProgress: onProgress,
      ),
    ),
  );
  if (result == null) return;
  if (result.edits.isNotEmpty) {
    final edits = ref.read(manualEditsProvider(bookId).notifier);
    edits.state = [...edits.state, ...result.edits];
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(result.summary()),
      duration: const Duration(seconds: 8),
    ),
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
              'Only these paragraphs are translated again, with the text '
              'around them as context. The rest stays as it is, and each '
              'batch can be undone.',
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
  const _ProgressDialog({required this.total, required this.run});

  final int total;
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
      title: const Text('Translating again'),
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
