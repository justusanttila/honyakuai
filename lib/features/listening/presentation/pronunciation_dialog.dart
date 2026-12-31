import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../../core/providers/ai_service_provider.dart';
import '../../../services/app_logger.dart';
import '../domain/book_listening.dart';
import '../domain/device_models.dart';
import '../domain/pronunciations.dart';

/// Writes out how a word sounds, to have it said that way in the whole
/// series or in every book. It can be heard before it is saved, and the AI suggests spellings
/// when it is asked to.
class PronunciationDialog extends ConsumerStatefulWidget {
  const PronunciationDialog._({
    required this.words,
    required this.listening,
    this.saved,
    this.word,
    this.sentence,
  });

  final Pronunciations words;
  final BookListening listening;

  /// What is changed, or null for a new word.
  final Spelling? saved;
  final String? word;

  /// Where [word] was read, to hear it there too.
  final String? sentence;

  /// Opens it on [saved], or on [word], which may be saved already. When
  /// something changed, the book is read on that way.
  static Future<void> show(
    BuildContext context, {
    required Pronunciations words,
    required BookListening listening,
    Spelling? saved,
    String? word,
    String? sentence,
  }) async {
    saved ??= word == null ? null : await words.of(word);
    if (!context.mounted) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => PronunciationDialog._(
        words: words,
        listening: listening,
        saved: saved,
        word: word,
        sentence: sentence,
      ),
    );
    await listening.endSample();
    if (changed ?? false) listening.again();
  }

  @override
  ConsumerState<PronunciationDialog> createState() =>
      _PronunciationDialogState();
}

class _PronunciationDialogState extends ConsumerState<PronunciationDialog> {
  late final _word = TextEditingController(
    text: widget.saved?.word ?? widget.word,
  );
  late final _sound = TextEditingController(text: widget.saved?.written);

  /// Whether it is saved for every book. The series is where a name belongs,
  /// so that is what it starts with.
  late bool _everywhere =
      widget.saved?.everywhere ?? widget.words.projectId == null;
  final _asking = CancelToken();
  bool _isAsking = false;
  bool _saving = false;
  List<String> _suggested = const [];
  String? _problem;

  @override
  void dispose() {
    _asking.cancel();
    _word.dispose();
    _sound.dispose();
    super.dispose();
  }

  String get _name => _word.text.trim();

  /// The word on its own, then in its sentence. Without a spelling it is as
  /// the voice says it now.
  void _hear() {
    if (_name.isEmpty) return;
    final sentence = widget.sentence;
    final sample = [
      '$_name.',
      if (sentence != null && sentence.length <= 250) sentence,
    ].join('\n\n');
    unawaited(
      widget.listening.tryVoice(
        widget.words.spelledOut(sample, _name, _sound.text),
      ),
    );
  }

  Future<void> _suggest() async {
    if (_name.isEmpty) return;
    final ai = ref.read(aiServiceProvider);
    if (ai == null) {
      setState(() => _problem = 'Choose a model in Settings first.');
      return;
    }
    setState(() {
      _isAsking = true;
      _problem = null;
    });
    List<String> found = const [];
    String? problem;
    try {
      found = await widget.words.suggest(
        ai,
        _name,
        sentence: widget.sentence,
        cancelToken: _asking,
      );
      if (found.isEmpty) problem = 'The AI had no spelling for it.';
    } catch (e, st) {
      if (!mounted) return;
      AppLogger().w('No spellings came', error: e, stackTrace: st);
      problem = 'The AI could not be asked: $e';
    }
    if (!mounted) return;
    setState(() {
      _isAsking = false;
      _problem = problem;
      if (found.isNotEmpty) _suggested = found;
    });
  }

  void _take(String spelling) {
    setState(() => _sound.text = spelling);
    _hear();
  }

  bool get _canSave =>
      !_saving &&
      _name.isNotEmpty &&
      Respellings.spoken(_sound.text).isNotEmpty;

  Future<void> _close(Future<void> Function() change) async {
    setState(() => _saving = true);
    try {
      await change();
      if (mounted) Navigator.pop(context, true);
    } catch (e, st) {
      AppLogger().e('Saving how a word is said', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = 'It could not be saved: $e';
      });
    }
  }

  Future<void> _save() => _close(
    () => widget.words.save(_name, _sound.text.trim(), everywhere: _everywhere),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saved = widget.saved;
    return ListenableBuilder(
      listenable: widget.listening,
      builder: (context, _) {
        final trying = widget.listening.isTrying;
        final problem =
            _problem ??
            (widget.listening.failed ? widget.listening.message : null);
        return AlertDialog(
          scrollable: true,
          title: Text(saved == null ? 'Pronunciation' : saved.word),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (saved == null) ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('pronunciation-word'),
                    controller: _word,
                    autofocus: widget.word == null,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Word'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const Key('pronunciation-sound'),
                  controller: _sound,
                  autofocus: saved != null || widget.word != null,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Sounds like',
                    hintText: 'shee-roh-gah-nay',
                    helperText: 'In plain letters, as English would spell it',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: trying ? 'Stop' : 'Hear it',
                      icon: Icon(trying ? Icons.stop : Icons.volume_up),
                      onPressed: trying ? widget.listening.endSample : _hear,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _hear(),
                ),
                const SizedBox(height: 12),
                if (_suggested.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final spelling in _suggested)
                        ActionChip(
                          avatar: const Icon(Icons.volume_up),
                          label: Text(spelling),
                          onPressed: () => _take(spelling),
                        ),
                    ],
                  ),
                if (_isAsking)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 22),
                    child: LinearProgressIndicator(),
                  )
                else
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        _suggested.isEmpty
                            ? 'Suggest spellings'
                            : 'Suggest again',
                      ),
                      onPressed: _name.isEmpty ? null : _suggest,
                    ),
                  ),
                if (problem != null)
                  Text(
                    problem,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                const SizedBox(height: 12),
                if (widget.words.voice case final voice?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Only for ${deviceModelName(voice)}. The other voices '
                      'keep their own.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (widget.words.projectId == null)
                  Text(
                    'Saved for all books, as this one is in no series.',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('This series')),
                      ButtonSegment(value: true, label: Text('All books')),
                    ],
                    selected: {_everywhere},
                    onSelectionChanged: (chosen) =>
                        setState(() => _everywhere = chosen.single),
                  ),
              ],
            ),
          ),
          actions: [
            if (saved != null)
              TextButton(
                onPressed: _saving
                    ? null
                    : () => _close(() => widget.words.remove(saved)),
                child: const Text('Remove'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}
