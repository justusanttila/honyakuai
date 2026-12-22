part of 'epub_batch_builder.dart';

List<TranslatableChapter> splitPageByDoubleNewlinesImpl(
  TranslatableChapter page,
  int maxSize, [
  PageSize size = _characters,
]) {
  if (size(page.htmlContent) <= maxSize) {
    return [page];
  }

  var parts = firstPassSplitByDoubleNewlinesImpl(page.htmlContent, maxSize, size);

  if (requiresSecondPassRebalanceImpl(parts, maxSize, size)) {
    parts = secondPassRebalanceByParagraphBoundariesImpl(
      page.htmlContent,
      maxSize,
      size,
    );
  }

  if (parts.isEmpty) {
    parts = [page.htmlContent];
  }

  final subPages = <TranslatableChapter>[];
  for (int i = 0; i < parts.length; i++) {
    final content = parts[i];
    final subId = parts.length > 1 ? '${page.id}_part_${i + 1}' : page.id;
    final subTitle = parts.length > 1 ? '${page.title} (Part ${i + 1})' : page.title;

    subPages.add(
      TranslatableChapter(
        id: subId,
        title: subTitle,
        htmlContent: content,
        htmlPrefix: page.htmlPrefix,
        htmlSuffix: page.htmlSuffix,
        imageRefs: page.imageRefs,
        pageType: page.pageType,
        sourceHref: page.sourceHref,
        originalFilename: page.originalFilename,
      ),
    );
  }

  return subPages;
}

/// Fills parts line by line and, when one would pass [maxSize], ends it at
/// its last blank line. Sizes are added up line by line, so a [size] that
/// reads Markdown runs once per line rather than once per growing part.
List<String> firstPassSplitByDoubleNewlinesImpl(
  String content,
  int maxSize, [
  PageSize size = _characters,
]) {
  final parts = <String>[];
  var currentPart = '';
  var currentSize = 0;
  final lines = content.split('\n');

  for (final line in lines) {
    final lineSize = size('$line\n');
    if (currentSize + lineSize > maxSize && currentPart.isNotEmpty) {
      final doubleNewlineIndex = currentPart.lastIndexOf('\n\n');
      final beforeSplit = doubleNewlineIndex < 0
          ? ''
          : currentPart.substring(0, doubleNewlineIndex);
      if (beforeSplit.isNotEmpty &&
          size(beforeSplit) > (maxSize * 0.3).round()) {
        final afterSplit = '${currentPart.substring(doubleNewlineIndex)}$line\n';
        parts.add(beforeSplit);
        currentPart = afterSplit;
        currentSize = size(afterSplit);
      } else {
        currentPart = '$currentPart$line\n';
        currentSize += lineSize;
      }
    } else {
      currentPart = '$currentPart$line\n';
      currentSize += lineSize;
    }
  }

  if (currentPart.isNotEmpty) {
    parts.add(currentPart);
  }

  return parts;
}

bool requiresSecondPassRebalanceImpl(
  List<String> parts,
  int maxSize, [
  PageSize size = _characters,
]) {
  if (parts.isEmpty) return false;
  final sizes = parts.map(size).toList()..sort();
  if (sizes.last > maxSize) return true;
  if (parts.length < 2) return false;

  final smallest = sizes.first;
  final largest = sizes.last;
  return smallest * 2 < largest;
}

List<String> secondPassRebalanceByParagraphBoundariesImpl(
  String content,
  int maxSize, [
  PageSize size = _characters,
]) {
  final paragraphBlocks = splitIntoParagraphBlocksImpl(content);
  if (paragraphBlocks.length <= 1) {
    return forceSplitByLineBoundariesImpl(content, maxSize, size);
  }

  final totalSize = paragraphBlocks.fold<int>(0, (sum, b) => sum + size(b));
  final minPartCount = (totalSize / maxSize).ceil();
  final targetSize = (totalSize / minPartCount).ceil();
  final softLimit = targetSize > maxSize ? maxSize : targetSize;

  return packBlocksIntoPartsImpl(
    paragraphBlocks,
    softLimit: softLimit,
    hardLimit: maxSize,
    size: size,
  );
}

List<String> splitIntoParagraphBlocksImpl(String content) {
  if (!content.contains('\n\n')) {
    return splitIntoLineBlocksImpl(content);
  }

  final rawParagraphs = content.split('\n\n');
  final blocks = <String>[];
  for (int i = 0; i < rawParagraphs.length; i++) {
    var block = rawParagraphs[i];
    if (i < rawParagraphs.length - 1) {
      block = '$block\n\n';
    }
    if (block.isNotEmpty) {
      blocks.add(block);
    }
  }
  return blocks;
}

List<String> splitIntoLineBlocksImpl(String content) {
  final lines = content.split('\n');
  final blocks = <String>[];
  for (int i = 0; i < lines.length; i++) {
    var block = lines[i];
    if (i < lines.length - 1) {
      block = '$block\n';
    }
    if (block.isNotEmpty) {
      blocks.add(block);
    }
  }
  return blocks;
}

List<String> forceSplitByLineBoundariesImpl(
  String content,
  int maxSize, [
  PageSize size = _characters,
]) {
  final lineBlocks = splitIntoLineBlocksImpl(content);
  return packBlocksIntoPartsImpl(
    lineBlocks,
    softLimit: maxSize,
    hardLimit: maxSize,
    size: size,
  );
}

List<String> packBlocksIntoPartsImpl(
  List<String> blocks, {
  required int softLimit,
  required int hardLimit,
  PageSize size = _characters,
}) {
  if (blocks.isEmpty) return const [];

  final parts = <String>[];
  final sizes = <int>[];
  final buffer = StringBuffer();
  var currentSize = 0;

  void flush() {
    if (buffer.isEmpty) return;
    parts.add(buffer.toString());
    sizes.add(currentSize);
    buffer.clear();
    currentSize = 0;
  }

  for (final block in blocks) {
    final blockSize = size(block);
    if (blockSize > hardLimit) {
      flush();
      for (final piece in forceSplitLongTextImpl(block, hardLimit, size)) {
        parts.add(piece);
        sizes.add(size(piece));
      }
      continue;
    }

    final exceedsSoft = buffer.isNotEmpty && currentSize + blockSize > softLimit;
    final exceedsHard = buffer.isNotEmpty && currentSize + blockSize > hardLimit;
    if (exceedsSoft || exceedsHard) {
      flush();
    }

    buffer.write(block);
    currentSize += blockSize;
  }

  flush();

  while (parts.length >= 2) {
    final last = sizes.last;
    final secondLast = sizes[sizes.length - 2];
    final isTinyTail = last < (softLimit * 0.5).round();
    final canMergeIntoPrevious = secondLast + last <= hardLimit;
    if (!isTinyTail || !canMergeIntoPrevious) {
      break;
    }
    parts[parts.length - 2] = parts[parts.length - 2] + parts.last;
    sizes[sizes.length - 2] = secondLast + last;
    parts.removeLast();
    sizes.removeLast();
  }

  return parts;
}

/// Cuts [text], a line with no break in it, into pieces of about equal
/// length and at most [maxSize]: by characters, in proportion when [size]
/// counts something else.
///
/// A web novel chapter is one such line, so each cut goes between two
/// paragraphs when it can, else after a line break or a sentence, and
/// never inside a tag: half a tag would show as text (`p>`) on both sides,
/// and a model given half a sentence makes up or repeats the rest. The
/// pieces put together are [text] again.
List<String> forceSplitLongTextImpl(
  String text,
  int maxSize, [
  PageSize size = _characters,
]) {
  final total = size(text);
  if (total <= maxSize) return [text];
  final chars = (text.length * maxSize / total).floor().clamp(1, text.length);

  final parts = <String>[];
  var start = 0;
  while (text.length - start > chars) {
    final left = text.length - start;
    final target = start + (left / (left / chars).ceil()).ceil();
    final end = _cutNear(text, start, target, start + chars);
    parts.add(text.substring(start, end));
    start = end;
  }
  if (start < text.length) parts.add(text.substring(start));
  return parts;
}

/// Where a piece of a page may end, best first: after a paragraph, a line
/// break, a sentence.
final _cutPoints = [
  RegExp('</(?:p|div|h[1-6]|li)>', caseSensitive: false),
  RegExp('<br[^<>]*>', caseSensitive: false),
  RegExp('[。！？」』!?]'),
];

/// What a cut must not go through: a tag, an entity, a picture's
/// placeholder.
final _unbreakable = RegExp(r'<[^<>]*>|&#?\w+;|\{\{IMG:\d+\}\}');

/// The place to end the piece of [text] from [start], near [target] and
/// not past [limit] unless a tag there is longer than the piece.
int _cutNear(String text, int start, int target, int limit) {
  final earliest = start + (target - start) ~/ 2;
  final window = text.substring(start, limit);
  final whole = [
    for (final m
        in _unbreakable
            .allMatches(text, start)
            .takeWhile((m) => m.start < limit))
      (m.start, m.end),
  ];
  bool inside(int at) => whole.any((w) => at > w.$1 && at < w.$2);

  for (final point in _cutPoints) {
    int? best;
    for (final m in point.allMatches(window)) {
      final at = start + m.end;
      if (at < earliest || inside(at)) continue;
      if (best == null || (at - target).abs() < (best - target).abs()) {
        best = at;
      }
    }
    if (best != null) return best;
  }
  for (final (from, to) in whole) {
    if (target > from && target < to) return from > start ? from : to;
  }
  return target;
}
