import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/book_listening.dart';

/// The voice reading the book, for the answers of the AI shown over its page.
/// Elsewhere there is none, and their buttons aren't there.
class AnswerVoice extends InheritedNotifier<BookListening> {
  const AnswerVoice({super.key, super.notifier, required super.child});

  static BookListening? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnswerVoice>()?.notifier;

  /// The voice as it is now, for what happens outside of a build.
  static BookListening? find(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AnswerVoice>()?.notifier;
}

/// Under an answer of the AI while the book is listened to: has the voice
/// read it, or stops that. The book waits, and goes on afterwards.
class ReadAnswerButton extends StatelessWidget {
  const ReadAnswerButton({super.key, required this.id, required this.text});

  /// Tells this answer from the others.
  final Object id;

  /// What the voice says.
  final String Function() text;

  @override
  Widget build(BuildContext context) {
    final voice = AnswerVoice.of(context);
    if (voice == null || !voice.isOn) return const SizedBox.shrink();
    final reads = voice.aside == id;
    final loads = reads && voice.status == ListeningStatus.preparing;
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('read-answer'),
        icon: loads
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(reads ? Icons.stop : Icons.volume_up_outlined, size: 18),
        label: Text(reads ? 'Stop' : 'Read aloud'),
        onPressed: () =>
            unawaited(reads ? voice.endAside() : voice.readAside(id, text())),
      ),
    );
  }
}
