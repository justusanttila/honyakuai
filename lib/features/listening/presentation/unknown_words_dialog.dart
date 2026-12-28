import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:read_aloud/read_aloud.dart';

/// Asks whether the AI should say how [words] are read, and waits for its
/// answer, so that the names are right from the first sentence on. Gives
/// back whether the user agreed; [onAlways] is called when they don't want
/// to be asked again.
Future<bool> showUnknownWords(
  BuildContext context, {
  required List<UnknownWord> words,
  required Future<void> Function() learn,
  required VoidCallback onAlways,
}) async {
  var agreed = false;
  await showDialog<void>(
    context: context,
    builder: (_) => _UnknownWords(
      words: words,
      learn: () {
        agreed = true;
        return learn();
      },
      onAlways: onAlways,
    ),
  );
  return agreed;
}

class _UnknownWords extends StatefulWidget {
  const _UnknownWords({
    required this.words,
    required this.learn,
    required this.onAlways,
  });

  final List<UnknownWord> words;
  final Future<void> Function() learn;
  final VoidCallback onAlways;

  @override
  State<_UnknownWords> createState() => _UnknownWordsState();
}

class _UnknownWordsState extends State<_UnknownWords> {
  bool _always = false;
  bool _asking = false;
  String? _problem;

  Future<void> _ask() async {
    if (_always) widget.onAlways();
    setState(() {
      _asking = true;
      _problem = null;
    });
    try {
      await widget.learn();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _asking = false;
        _problem = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.words.length;
    final some = widget.words.take(5).map((word) => word.text).join(', ');
    final problem = _problem;
    return AlertDialog(
      scrollable: true,
      title: Text(
        count == 1
            ? 'The voice doesn’t know 1 word'
            : 'The voice doesn’t know $count words',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(count > 5 ? '$some and ${count - 5} more.' : '$some.'),
          const SizedBox(height: 12),
          if (_asking) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            const Text('Asking the AI how they are said…'),
          ] else if (problem != null)
            Text(
              problem,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else ...[
            const Text(
              'The AI can say how they are read. Each is sent with a sentence '
              'it is in. Otherwise the voice guesses.',
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _always,
              onChanged: (value) => setState(() => _always = value!),
              title: const Text('Always, right after translating'),
            ),
          ],
        ],
      ),
      actions: _asking
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Start without waiting'),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(problem == null ? 'Not now' : 'Listen anyway'),
              ),
              FilledButton(
                onPressed: _ask,
                child: Text(problem == null ? 'Ask the AI' : 'Try again'),
              ),
            ],
    );
  }
}
