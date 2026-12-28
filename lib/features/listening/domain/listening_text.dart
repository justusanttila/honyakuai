import 'package:read_aloud/read_aloud.dart';

import '../../reader/domain/reader_document.dart';

/// Words of one block of a chapter, in the block's own text.
typedef SpokenRange = ({int block, int start, int end});

/// A chapter's text in one piece for the voice, and the way back from a
/// place in it to the block it came from.
class ListeningText {
  ListeningText._(this.chapter, this.text, this._pieces, this.isComplete);

  /// Joins the blocks of [chapter] that are text. It ends before the first
  /// paragraph without a translation: an English voice can't read those, and
  /// leaving them out without a word would skip a part of the story.
  factory ListeningText.of(ReaderChapter chapter) {
    final text = StringBuffer();
    final pieces = <({int block, int start, int length})>[];
    for (final (index, block) in chapter.blocks.indexed) {
      if (block is! ReaderTextBlock) continue;
      if (block.untranslated) {
        return ListeningText._(chapter.key, text.toString(), pieces, false);
      }
      final plain = block.text.plain;
      if (plain.trim().isEmpty) continue;
      if (text.isNotEmpty) text.write('\n');
      pieces.add((block: index, start: text.length, length: plain.length));
      text.write(plain);
    }
    return ListeningText._(chapter.key, text.toString(), pieces, true);
  }

  /// The chapter's key.
  final String chapter;
  final String text;
  final List<({int block, int start, int length})> _pieces;

  /// Whether it goes to the end of the chapter.
  final bool isComplete;

  late final List<TextSentence> _sentences = splitSentences(text);

  /// Where the text at [offset] of [block] is in [text]; for a block with
  /// nothing to read, where the next one that has starts.
  int _indexOf(int block, int offset) {
    for (final piece in _pieces) {
      if (piece.block == block) {
        return piece.start + offset.clamp(0, piece.length);
      }
      if (piece.block > block) return piece.start;
    }
    return text.length;
  }

  /// The start of the sentence that has the place at [offset] of [block].
  int sentenceAt(int block, int offset) {
    final index = _indexOf(block, offset);
    return index >= text.length ? text.length : sentenceHolding(index);
  }

  /// The start of the sentence at [index] of [text], or of the last one
  /// before it.
  int sentenceHolding(int index) {
    if (_sentences.isEmpty) return text.length;
    return _sentences
        .lastWhere(
          (sentence) => sentence.start <= index,
          orElse: () => _sentences.first,
        )
        .start;
  }

  /// The first sentence that starts at [offset] of [block] or later. A page
  /// often starts in the middle of one, and the voice shouldn't turn back.
  int sentenceFrom(int block, int offset) =>
      sentenceAfter(_indexOf(block, offset)) ?? text.length;

  /// The start of the first sentence at [index] or after it, or null at the
  /// end.
  int? sentenceAfter(int index) => _sentences
      .where((sentence) => sentence.start >= index)
      .firstOrNull
      ?.start;

  /// Where the sentence that starts at [start] ends.
  int endOf(int start) => _sentences
      .firstWhere(
        (sentence) => sentence.start >= start,
        orElse: () => TextSentence(start, text.length, endsParagraph: true),
      )
      .end;

  /// The start of the last sentence before [index], or null at the start.
  int? sentenceBefore(int index) =>
      _sentences.where((sentence) => sentence.start < index).lastOrNull?.start;

  /// The block and the place in it at [index] of [text].
  ({int block, int offset}) placeAt(int index) {
    final piece = _pieces.lastWhere(
      (piece) => piece.start <= index,
      orElse: () => _pieces.first,
    );
    return (
      block: piece.block,
      offset: (index - piece.start).clamp(0, piece.length),
    );
  }

  /// What lies from [start] to [end] of [text], block by block.
  List<SpokenRange> rangesOf(int start, int end) => [
    for (final piece in _pieces)
      if (piece.start < end && piece.start + piece.length > start)
        (
          block: piece.block,
          start: (start - piece.start).clamp(0, piece.length),
          end: (end - piece.start).clamp(0, piece.length),
        ),
  ];
}
