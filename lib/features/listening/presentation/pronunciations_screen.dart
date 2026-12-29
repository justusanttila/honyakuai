import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../domain/book_listening.dart';
import '../domain/pronunciations.dart';
import 'pronunciation_dialog.dart';

/// The words of a series that are said as the user wrote them out, to hear,
/// change and remove them.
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
  late final _words = widget.words.watch();

  void _edit([WordReadingData? saved]) => unawaited(
    PronunciationDialog.show(
      context,
      words: widget.words,
      listening: widget.listening,
      saved: saved,
    ),
  );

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
                'When the voice says a name wrong, select it in the book and '
                'choose Pronunciation. The words you save for this series are '
                'listed here.',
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
              title: Text(word.word),
              subtitle: Text(word.respelling!),
              trailing: IconButton(
                tooltip: 'Hear ${word.word}',
                icon: const Icon(Icons.volume_up),
                onPressed: () =>
                    unawaited(widget.listening.tryVoice('${word.word}.')),
              ),
              onTap: () => _edit(word),
            );
          },
        );
      },
    ),
  );
}
