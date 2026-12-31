import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/book_listening.dart';
import 'edits_aloud.dart';

/// The voice reading the book, for the answers of the AI shown over its page.
/// Elsewhere there is none, and their buttons aren't there.
class AnswerVoice extends InheritedNotifier<BookListening> {
  const AnswerVoice({
    super.key,
    super.notifier,
    this.edits,
    required super.child,
  });

  /// Has the voice ask about the changes the AI proposes, in a build that
  /// hears the answer.
  final EditsAloud? edits;

  static BookListening? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnswerVoice>()?.notifier;

  static EditsAloud? editsOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AnswerVoice>()?.edits;

  /// The voice as it is now, for what happens outside of a build.
  static BookListening? find(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AnswerVoice>()?.notifier;
}

/// In the bar over the answers of the AI while the book is listened to: has
/// the voice read the newest one, or stops what it reads of them. The book
/// waits, and goes on afterwards. Its place stays the same however long the
/// answer is, and also before there is one.
class ReadAnswerButton extends StatelessWidget {
  const ReadAnswerButton({
    super.key,
    required this.answer,
    required this.spoken,
  });

  /// The newest answer, with what tells it from the others, or null while
  /// there is none.
  final ({Object id, String text})? answer;

  /// What the voice says for an answer's text.
  final String Function(String text) spoken;

  @override
  Widget build(BuildContext context) {
    final voice = AnswerVoice.of(context);
    if (voice == null || !voice.isOn) return const SizedBox.shrink();
    final reads = voice.aside != null && !voice.givesWay;
    final loads = reads && voice.status == ListeningStatus.preparing;
    final answer = this.answer;
    return IconButton(
      key: const ValueKey('read-answer'),
      tooltip: reads ? 'Stop reading the answer' : 'Read the answer aloud',
      icon: loads
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(reads ? Icons.stop : Icons.volume_up_outlined),
      onPressed: reads
          ? () => unawaited(voice.endAside())
          : answer == null
          ? null
          : () => unawaited(voice.readAside(answer.id, spoken(answer.text))),
    );
  }
}
