import '../../ai/domain/services/ai_service.dart';
import 'editor_chat.dart';

/// Asks the model for a short title for a chat with the assistant, from
/// what was said at its start, so it can be found again among the recent
/// ones: a first question is often no more than "why is this he?". Null
/// when the answer holds none.
Future<String?> writeChatTitle(AIService ai, List<EditorEntry> entries) async {
  final start = _startOf(entries);
  if (start.isEmpty) return null;
  final answer = await ai.generateCompletion(
    messages: [
      {
        'role': 'user',
        'content':
            'Below is the start of a chat between a reader and the assistant '
            'that translates a novel for them. Give the chat a title of 2 to '
            '7 words that says what it is about, so the reader can find it '
            'in a list of chats about this book: name the character, word or '
            'chapter it concerns, such as "Haruka\'s pronoun in chapter 3". '
            'A paragraph such as c12.3 is in chapter 12; name the chapter, '
            'not the paragraph. Write it in the language the reader writes '
            'in. Answer with the title only.\n\n<chat>\n$start\n</chat>',
      },
    ],
    maxTokens: _maxTokens,
    temperature: 0.3,
  );
  return chatTitleIn(answer);
}

/// Room for a thinking model's thinking on top of the title.
const _maxTokens = 4000;

/// The title in the model's [answer], without the quotes, Markdown or label
/// some models put around it.
String? chatTitleIn(String answer) {
  final line = answer
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .firstOrNull;
  if (line == null) return null;
  final title = line
      .replaceAll(RegExp(r'[*_#`]+'), '')
      .trim()
      .replaceFirst(RegExp(r'^title\s*:\s*', caseSensitive: false), '')
      .replaceAll(RegExp(r'^["“”「『]+|["“”」』.。]+$'), '')
      .trim();
  return title.isEmpty ? null : clipChatTitle(title);
}

/// [text] on one line and short enough for the list of recent chats.
String clipChatTitle(String text) {
  final flat = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return flat.runes.length <= 80
      ? flat
      : '${String.fromCharCodes(flat.runes.take(80)).trimRight()}…';
}

/// The first few messages, each cut short.
String _startOf(List<EditorEntry> entries) {
  final lines = <String>[];
  for (final e in entries) {
    if (lines.length == 6) break;
    switch (e) {
      case UserEntry():
        final about = e.added.isEmpty ? '' : ' (about ${e.added.join(', ')})';
        lines.add('Reader$about: ${_cut(e.text)}');
      case AssistantEntry() when e.text.trim().isNotEmpty:
        lines.add('Assistant: ${_cut(e.text)}');
      case ProposalEntry():
        lines.add('Assistant proposed: ${_cut(e.proposal.preview.title)}');
      default:
    }
  }
  return lines.join('\n');
}

String _cut(String text) {
  final flat = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return flat.runes.length <= 500
      ? flat
      : '${String.fromCharCodes(flat.runes.take(500))}…';
}
