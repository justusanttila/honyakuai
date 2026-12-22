import 'dart:async';

import 'package:conversation_ui/conversation_ui.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/language/book_languages.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../../reader/domain/original_text.dart';
import '../../domain/passage_explainer.dart';
import '../review_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// Asks the model to explain [selection], which lies in paragraphs [first]
/// to [last] of batch [batchIndex], and shows the answer in a bottom sheet
/// where follow-up questions can be asked. [englishOverride] is the
/// paragraph's English as it is being edited, when it differs from the
/// saved one.
Future<void> explainSelection(
  BuildContext context,
  WidgetRef ref, {
  required String bookId,
  required int batchIndex,
  required int first,
  int? last,
  required String selection,
  String? englishOverride,
  bool inSource = false,
  bool original = false,
}) async {
  final snacks = Snacks.of(context);
  final ai = ref.read(aiServiceProvider);
  if (ai == null) {
    snacks.warning('Choose a model in Settings first.');
    return;
  }
  final repository = ref.read(reviewRepositoryProvider);
  final database = ref.read(databaseProvider);
  final projectId = ref.read(currentProjectIdProvider);
  ExplainContext? explain;
  try {
    final batch = await repository.batch(bookId, batchIndex);
    final glossary = await loadGlossary(
      database,
      projectId,
    ).catchError((_) => <Never>[]);
    final languages = await languagesOfBook(
      database,
      bookId,
      ref.read(targetLanguageProvider),
    );
    explain = ExplainContext.fromDocument(
      // A book read as is: the paragraphs as the reader shows them, with
      // no translation.
      original
          ? originalDocument(batch.batchIndex, batch.row.originalText)
          : batch.document,
      untranslated: original,
      languages: languages,
      first: first,
      last: last,
      selection: selection,
      englishOverride: englishOverride,
      glossary: glossary,
      inSource: inSource,
    );
  } catch (_) {
    explain = null;
  }
  if (!context.mounted) return;
  if (explain == null) {
    snacks.error('Could not find that paragraph.');
    return;
  }
  await showExplainSheet(context, PassageExplainer(ai: ai, context: explain));
}

/// Shows [explainer]'s answer about its selection as it streams in.
Future<void> showExplainSheet(
  BuildContext context,
  PassageExplainer explainer,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => ExplainSheet(explainer: explainer),
);

class ExplainSheet extends StatefulWidget {
  const ExplainSheet({super.key, required this.explainer});

  final PassageExplainer explainer;

  @override
  State<ExplainSheet> createState() => _ExplainSheetState();
}

class _ExplainSheetState extends State<ExplainSheet> {
  final _turns = <ExplainTurn>[];
  final _question = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<String>? _subscription;
  CancelToken? _cancel;
  GenerationPhase _phase = GenerationPhase.waiting;
  Object? _error;
  bool _showSource = false;

  bool get _busy => _subscription != null;

  @override
  void initState() {
    super.initState();
    _ask(null);
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _subscription?.cancel();
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ask(String? question) {
    _turns.add(ExplainTurn(question));
    _run();
  }

  void _run() {
    final turn = _turns.last;
    turn.answer = '';
    _error = null;
    _phase = GenerationPhase.waiting;
    final cancel = _cancel = CancelToken();
    _subscription = widget.explainer
        .answer(
          _turns,
          cancelToken: cancel,
          onProgress: (phase, _, _) {
            if (phase != _phase && mounted) setState(() => _phase = phase);
          },
        )
        .listen(
          (chunk) {
            if (!mounted) return;
            setState(() => turn.answer += chunk);
            // The answer to a question grows below it; the view stays put.
            if (turn.question == null) _followEnd();
          },
          onError: (Object e) {
            if (!mounted) return;
            setState(() {
              _subscription = null;
              final cancelled =
                  e is DioException && e.type == DioExceptionType.cancel;
              if (!cancelled) _error = e;
              if (cancelled && turn.answer.isEmpty) turn.answer = '(Stopped.)';
            });
          },
          onDone: () {
            if (!mounted) return;
            setState(() {
              _subscription = null;
              if (turn.answer.trim().isEmpty && _error == null) {
                _error = 'The model sent an empty answer.';
              }
            });
          },
          cancelOnError: true,
        );
    if (mounted) setState(() {});
  }

  void _stop() {
    _cancel?.cancel();
  }

  void _send() {
    final text = _question.text.trim();
    if (text.isEmpty || _busy) return;
    _question.clear();
    FocusScope.of(context).unfocus();
    setState(() => _ask(text));
    _showQuestion();
  }

  /// Moves the question just sent to the top, its answer coming in below.
  /// The last turn is at least as tall as the view, so the end of the list
  /// is where the question is at the top.
  void _showQuestion() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _followEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      // Only follow when already at (or near) the end.
      if (position.maxScrollExtent - position.pixels < 120) {
        _scroll.jumpTo(position.maxScrollExtent);
      }
    });
  }

  String get _status => switch (_phase) {
    GenerationPhase.thinking => 'Thinking…',
    _ => 'Asking the model…',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final explain = widget.explainer.context;
    final source = explain.target.map((p) => p.source.trim()).join('\n');
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    final before = <Widget>[
      Text(
        '“${explain.selection}”',
        style: theme.textTheme.titleMedium?.copyWith(
          fontStyle: FontStyle.italic,
        ),
      ),
      const SizedBox(height: 6),
      InkWell(
        key: const ValueKey('explain-source'),
        onTap: () => setState(() => _showSource = !_showSource),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            source,
            maxLines: _showSource ? null : 2,
            overflow: _showSource ? null : TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      const Divider(height: 24),
    ];
    // The last question with its answer, once there is one.
    final asked = <Widget>[];
    for (var i = 0; i < _turns.length; i++) {
      final turn = _turns[i];
      final last = i == _turns.length - 1;
      final children = last && turn.question != null ? asked : before;
      if (turn.question != null) {
        children.add(
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              margin: const EdgeInsets.only(left: 48, top: 8, bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(turn.question!, style: ChatText.of(context)),
            ),
          ),
        );
      }
      if (turn.answer.isNotEmpty) {
        children.add(
          ChatText.sized(context, MarkdownBlockView(source: turn.answer)),
        );
      }
      if (last && _busy && turn.answer.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Text(_status, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        );
      }
      if (last && _error != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Could not get an answer: $_error',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('explain-retry'),
                  onPressed: _run,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
    }

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...before,
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: asked.isEmpty ? 0 : constraints.maxHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: asked,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.enter): _send,
                      },
                      child: TextField(
                        key: const ValueKey('explain-question'),
                        controller: _question,
                        minLines: 1,
                        maxLines: 4,
                        textAlignVertical: TextAlignVertical.top,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Ask a follow-up',
                          isDense: true,
                          contentPadding: ChatComposerStyle.densePadding,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _busy
                      ? IconButton(
                          key: const ValueKey('explain-stop'),
                          tooltip: 'Stop',
                          onPressed: _stop,
                          icon: const Icon(Icons.stop_circle_outlined),
                        )
                      : IconButton(
                          key: const ValueKey('explain-send'),
                          tooltip: 'Send',
                          onPressed: _send,
                          icon: const Icon(Icons.send),
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
