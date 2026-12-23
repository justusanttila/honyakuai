import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../domain/passage_retranslator.dart';
import '../review_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// Translates the paragraphs [aliases] again, with what their notes say is
/// wrong: runs with a progress dialog and reports the result. [first] says so
/// when the paragraphs have no translation yet.
Future<void> translatePassagesAgain(
  BuildContext context,
  WidgetRef ref,
  String bookId, {
  required Set<String> aliases,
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

  final targets = flaggedPassages(chapters, aliases: aliases);
  if (targets.isEmpty) {
    snacks.info('There is no original text to translate here.');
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
