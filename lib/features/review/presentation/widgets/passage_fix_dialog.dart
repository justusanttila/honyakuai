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
/// and reports the result. [onlyChapter] limits it to the chapter at that
/// index; where it asks, the user can take the whole book instead. [first] says so when the paragraphs have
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
  var scope = onlyChapter;
  if (aliases == null && kinds == null) {
    final inBook = flaggedCounts(chapters);
    if (inBook.isEmpty) {
      snacks.info('No flagged passages to translate again.');
      return;
    }
    final picked = await showDialog<({Set<String> kinds, bool wholeBook})>(
      context: context,
      builder: (_) => _KindsDialog(
        inBook: inBook,
        inChapter: onlyChapter == null
            ? const {}
            : flaggedCounts(chapters, onlyChapter: onlyChapter),
        chapterNumber: onlyChapter == null ? null : onlyChapter + 1,
      ),
    );
    if (picked == null || picked.kinds.isEmpty || !context.mounted) return;
    chosen = picked.kinds;
    if (picked.wholeBook) scope = null;
  }

  final targets = flaggedPassages(
    chapters,
    kinds: chosen,
    onlyChapter: scope,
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
  const _KindsDialog({
    required this.inBook,
    required this.inChapter,
    required this.chapterNumber,
  });

  /// How many paragraphs have each kind of flag, in the book and in the
  /// chapter it was opened from.
  final Map<String, int> inBook;
  final Map<String, int> inChapter;

  /// Null when it is about the whole book.
  final int? chapterNumber;

  @override
  State<_KindsDialog> createState() => _KindsDialogState();
}

class _KindsDialogState extends State<_KindsDialog> {
  late bool _wholeBook = widget.inChapter.isEmpty;

  Map<String, int> get _counts => _wholeBook ? widget.inBook : widget.inChapter;

  late Set<String> _picked = _usual();

  // Glossary flags are off by default: they are often fine as they are.
  Set<String> _usual() => {
    for (final kind in _counts.keys)
      if (kind != PassageFlagKind.glossary || _counts.length == 1) kind,
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _wholeBook
            ? 'Translate flagged passages again'
            : 'Translate flagged passages of chapter '
                  '${widget.chapterNumber} again',
      ),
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
              if (_counts.containsKey(kind))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _picked.contains(kind),
                  title: Text(PassageFlagKind.label(kind)),
                  subtitle: Text(
                    _counts[kind] == 1
                        ? '1 paragraph'
                        : '${_counts[kind]} paragraphs',
                  ),
                  onChanged: (on) => setState(
                    () => on == true ? _picked.add(kind) : _picked.remove(kind),
                  ),
                ),
            if (widget.inChapter.isNotEmpty)
              SwitchListTile(
                key: const Key('passages-whole-book'),
                contentPadding: EdgeInsets.zero,
                title: const Text('In the whole book'),
                value: _wholeBook,
                onChanged: (on) => setState(() {
                  _wholeBook = on;
                  _picked = _usual();
                }),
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
              : () => Navigator.pop(context, (
                  kinds: _picked,
                  wholeBook: _wholeBook,
                )),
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
