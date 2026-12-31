import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:read_aloud/read_aloud.dart' show SpeechModel;

import '../domain/book_listening.dart';
import '../domain/device_models.dart';
import '../domain/pronunciations.dart';
import 'pronunciation_dialog.dart';

/// The words that are said as the user wrote them out, those of the series
/// and those for every book, to hear, change and remove them.
class PronunciationsScreen extends StatefulWidget {
  const PronunciationsScreen({
    super.key,
    required this.words,
    required this.listening,
  });

  final Pronunciations words;
  final BookListening listening;

  @override
  State<PronunciationsScreen> createState() => _PronunciationsScreenState();
}

class _PronunciationsScreenState extends State<PronunciationsScreen> {
  late final _ofSeries = widget.words.watchSeries();
  late final _everywhere = widget.words.watchEverywhere();

  /// What the other voices have and this one could take over.
  List<Spelling> _missing = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_lookForMissing());
  }

  Future<void> _lookForMissing() async {
    final missing = await widget.words.missing();
    if (mounted) setState(() => _missing = missing);
  }

  Future<void> _copyMissing() async {
    await widget.words.copyMissing();
    widget.listening.again();
    await _lookForMissing();
  }

  Future<void> _edit([Spelling? saved]) async {
    await PronunciationDialog.show(
      context,
      words: widget.words,
      listening: widget.listening,
      saved: saved,
    );
    await _lookForMissing();
  }

  /// Says whose words these are, for a voice that has its own.
  Widget _about(SpeechModel voice) {
    final count = _missing.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'These words are only for ${deviceModelName(voice)}, which reads '
            'names in its own way. The other voices keep theirs.',
          ),
          if (count > 0)
            TextButton.icon(
              icon: const Icon(Icons.copy_all),
              label: Text(
                count == 1
                    ? 'Copy 1 word from the other voices'
                    : 'Copy $count words from the other voices',
              ),
              onPressed: _copyMissing,
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    // Once the screen is gone: the reader below it hears of it.
    unawaited(Future.microtask(widget.listening.endSample));
    super.dispose();
  }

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
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.words.voice case final voice?) _about(voice),
        Expanded(child: _list()),
      ],
    ),
  );

  Widget _list() => StreamBuilder(
    stream: _ofSeries,
    builder: (context, ofSeries) => StreamBuilder(
      stream: _everywhere,
      builder: (context, everywhere) {
        if (!ofSeries.hasData || !everywhere.hasData) {
          return const SizedBox.shrink();
        }
        final lists = [
          ('This series', ofSeries.requireData),
          ('All books', everywhere.requireData),
        ];
        if (lists.every((list) => list.$2.isEmpty)) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'When the voice says a name wrong, select it in the book '
                'while listening and choose Pronunciation. The words you '
                'save are listed here.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView(
          children: [
            for (final (title, words) in lists)
              if (words.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                for (final word in words)
                  ListTile(
                    title: Text(word.word),
                    subtitle: Text(word.written),
                    trailing: IconButton(
                      tooltip: 'Hear ${word.word}',
                      icon: const Icon(Icons.volume_up),
                      // As it is written here: the series may have another.
                      onPressed: () => unawaited(
                        widget.listening.tryVoice(
                          widget.words.spelledOut(
                            '${word.word}.',
                            word.word,
                            word.written,
                          ),
                        ),
                      ),
                    ),
                    onTap: () => _edit(word),
                  ),
              ],
          ],
        );
      },
    ),
  );
}
