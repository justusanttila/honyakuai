import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../domain/book_listening.dart';
import '../domain/word_learning.dart';

/// The names of a series that the voice has learned, to hear them and to
/// put them right.
class PronunciationsScreen extends ConsumerStatefulWidget {
  const PronunciationsScreen({
    super.key,
    required this.listening,
    required this.names,
  });

  final BookListening listening;
  final WordLearning names;

  @override
  ConsumerState<PronunciationsScreen> createState() =>
      _PronunciationsScreenState();
}

class _PronunciationsScreenState extends ConsumerState<PronunciationsScreen> {
  late final Stream<List<WordReadingData>> _words = widget
      .names
      .db
      .wordReadingsDao
      .watchSeries(widget.names.projectId);

  /// Whether a word was played, rather than the book.
  bool _played = false;

  void _play(String word) {
    _played = true;
    unawaited(widget.listening.tryVoice(word));
  }

  Future<void> _edit([WordReadingData? saved]) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditReading(
        saved: saved,
        names: widget.names,
        listening: widget.listening,
        onPlay: _play,
      ),
    );
    widget.names.forget();
  }

  @override
  void dispose() {
    if (_played) unawaited(widget.listening.stop());
    super.dispose();
  }

  static String _said(WordReadingData word) => switch (word.respelling) {
    final written? => 'As you wrote it: $written',
    null when word.symbols.isEmpty => 'Guessed: the AI had no answer',
    null => 'From the AI',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pronunciations'),
      actions: [
        IconButton(
          tooltip: 'Add a word',
          icon: const Icon(Icons.add),
          onPressed: _edit,
        ),
      ],
    ),
    body: StreamBuilder(
      stream: _words,
      builder: (context, snapshot) {
        final words = snapshot.data;
        if (words == null) return const SizedBox.shrink();
        if (words.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No names yet. They come here once the AI was asked for them, '
                'or add one that the voice says wrong.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.builder(
          itemCount: words.length,
          itemBuilder: (context, i) {
            final word = words[i];
            return ListTile(
              leading: IconButton(
                tooltip: 'Hear ${word.word}',
                icon: const Icon(Icons.volume_up),
                onPressed: () => _play(word.word),
              ),
              title: Text(word.word),
              subtitle: Text(_said(word)),
              onTap: () => _edit(word),
            );
          },
        );
      },
    ),
  );
}

/// Corrects how [saved] is said, or adds a word when it is null.
class _EditReading extends ConsumerStatefulWidget {
  const _EditReading({
    required this.saved,
    required this.names,
    required this.listening,
    required this.onPlay,
  });

  final WordReadingData? saved;
  final WordLearning names;
  final BookListening listening;
  final ValueChanged<String> onPlay;

  @override
  ConsumerState<_EditReading> createState() => _EditReadingState();
}

class _EditReadingState extends ConsumerState<_EditReading> {
  late final _word = TextEditingController(text: widget.saved?.word);
  late final _sound = TextEditingController(text: widget.saved?.respelling);
  bool _asking = false;
  String? _problem;

  @override
  void dispose() {
    _word.dispose();
    _sound.dispose();
    super.dispose();
  }

  /// The sound of what is typed; without one it says what is missing.
  Future<String?> _typed() async {
    final word = _word.text.trim();
    if (word.isEmpty || word.contains(RegExp(r'\s'))) {
      setState(() => _problem = 'Write one word. A full name is two.');
      return null;
    }
    final symbols = await widget.listening.output.soundOf(_sound.text.trim());
    if (mounted) {
      setState(
        () => _problem = symbols == null
            ? 'Write how it sounds, in English letters.'
            : null,
      );
    }
    return symbols;
  }

  Future<void> _hear() async {
    if (_sound.text.trim().isEmpty && widget.saved != null) {
      widget.names.forget();
      widget.onPlay(widget.saved!.word);
      return;
    }
    final symbols = await _typed();
    if (symbols == null || !mounted) return;
    widget.names.tryOut(_word.text.trim(), symbols);
    widget.onPlay(_word.text.trim());
  }

  Future<void> _save() async {
    final written = _sound.text.trim();
    if (widget.saved case final saved?
        when written == (saved.respelling ?? '')) {
      Navigator.pop(context);
      return;
    }
    final symbols = await _typed();
    if (symbols == null) return;
    await widget.names.correct(
      _word.text.trim(),
      symbols: symbols,
      respelling: written,
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _askAgain(WordReadingData saved) async {
    final ai = ref.read(aiServiceProvider);
    if (ai == null) {
      Snacks.of(context).warning('Choose a model in Settings first.');
      return;
    }
    setState(() {
      _asking = true;
      _problem = null;
    });
    String? problem;
    try {
      if (!await widget.names.askAgain(saved, readingModelFor(ai))) {
        problem = '${const UselessAnswer()}';
      }
    } catch (e) {
      problem = '$e';
    }
    if (!mounted) return;
    if (problem == null) {
      widget.onPlay(saved.word);
      Navigator.pop(context);
      return;
    }
    setState(() {
      _asking = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    return AlertDialog(
      scrollable: true,
      title: Text(saved?.word ?? 'Add a word'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (saved == null) ...[
            TextField(
              controller: _word,
              autofocus: true,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Word'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _sound,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Sounds like',
              hintText: 'shee-roh-GAH-nay',
              helperText: 'In syllables, the strongest in capitals',
              errorText: _problem,
              errorMaxLines: 4,
              suffixIcon: IconButton(
                tooltip: 'Hear it',
                icon: const Icon(Icons.volume_up),
                onPressed: _hear,
              ),
            ),
            onSubmitted: (_) => _hear(),
          ),
          if (saved != null) ...[
            const SizedBox(height: 12),
            if (_asking)
              const LinearProgressIndicator()
            else
              Wrap(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Ask the AI again'),
                    onPressed: () => _askAgain(saved),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remove'),
                    onPressed: () async {
                      await widget.names.remove(saved);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ],
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _asking ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
