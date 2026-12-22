import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ai/presentation/chat_text.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../domain/paragraph_mentions.dart';
import '../review_providers.dart';

/// Shows [spans] of the book over the chat, original and translation as they
/// are now, so a paragraph can be checked without leaving the conversation.
/// [words] are those of the original that were selected in a paragraph, by
/// its alias. [onOpenInReview] gets the paragraphs of the first chapter.
Future<void> showParagraphs(
  BuildContext context, {
  required String bookId,
  required List<ParagraphSpan> spans,
  Map<String, String> words = const {},
  ValueChanged<List<String>>? onOpenInReview,
}) async {
  if (spans.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
      ),
      child: _Paragraphs(
        bookId: bookId,
        spans: spans,
        words: words,
        onOpenInReview: onOpenInReview == null
            ? null
            : (aliases) {
                Navigator.pop(sheetContext);
                onOpenInReview(aliases);
              },
      ),
    ),
  );
}

/// An answer in a chat, in which a tap on a paragraph's name shows it.
class AnswerText extends StatelessWidget {
  const AnswerText({
    super.key,
    required this.text,
    required this.bookId,
    this.onOpenInReview,
  });

  final String text;
  final String bookId;
  final ValueChanged<List<String>>? onOpenInReview;

  @override
  Widget build(BuildContext context) => ChatText.sized(
    context,
    MarkdownBlockView(
      source: ParagraphMentions.link(text),
      onTapLink: (_, href, _) {
        final span = ParagraphMentions.target(href);
        if (span == null) return;
        showParagraphs(
          context,
          bookId: bookId,
          spans: [span],
          onOpenInReview: onOpenInReview,
        );
      },
    ),
  );
}

class _Paragraphs extends ConsumerWidget {
  const _Paragraphs({
    required this.bookId,
    required this.spans,
    required this.words,
    required this.onOpenInReview,
  });

  final String bookId;
  final List<ParagraphSpan> spans;
  final Map<String, String> words;
  final ValueChanged<List<String>>? onOpenInReview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final children = <Widget>[];
    final toOpen = <String>[];
    var loading = false;
    int? shownChapter;
    for (final span in spans) {
      final chapter = ref.watch(
        openChapterProvider((bookId: bookId, chapterIndex: span.chapterIndex)),
      );
      if (chapter.isLoading && !chapter.hasValue) {
        loading = true;
        continue;
      }
      final found = [
        for (final p
            in chapter.value?.document.paragraphs ?? const <ChapterParagraph>[])
          if (p.lastNumber >= span.from && p.number <= span.to) p,
      ];
      if (found.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${ChapterText.aliasFor(span.chapterIndex, span.from)} is not '
              'in the book.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        );
        continue;
      }
      if (shownChapter != span.chapterIndex) {
        shownChapter = span.chapterIndex;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              chapter.value!.label,
              style: theme.textTheme.titleSmall,
            ),
          ),
        );
      }
      for (final p in found) {
        if (span.chapterIndex == spans.first.chapterIndex) toOpen.add(p.alias);
        children.add(_Paragraph(paragraph: p, words: words[p.alias] ?? ''));
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: loading
              ? const Center(
                  heightFactor: 3,
                  child: CircularProgressIndicator(),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
        ),
        if (onOpenInReview != null && toOpen.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => onOpenInReview!(toOpen),
                child: const Text('Open in Review'),
              ),
            ),
          ),
      ],
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph({required this.paragraph, required this.words});

  final ChapterParagraph paragraph;
  final String words;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final translation = paragraph.translation;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            paragraph.alias,
            style: theme.textTheme.labelMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 2),
          SelectableText(
            paragraph.source,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          SelectableText(
            translation ?? 'Not translated',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontStyle: translation == null ? FontStyle.italic : null,
            ),
          ),
          if (words.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Selected: $words',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
        ],
      ),
    );
  }
}
