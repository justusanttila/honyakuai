part of 'epub_batch_builder.dart';

List<TranslatableChapter> splitPageByDoubleNewlinesImpl(
  TranslatableChapter page,
  int maxSize,
) {
  if (page.htmlContent.length <= maxSize) {
    return [page];
  }

  var parts = firstPassSplitByDoubleNewlinesImpl(page.htmlContent, maxSize);

  if (requiresSecondPassRebalanceImpl(parts, maxSize)) {
    parts = secondPassRebalanceByParagraphBoundariesImpl(page.htmlContent, maxSize);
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

List<String> firstPassSplitByDoubleNewlinesImpl(String content, int maxSize) {
  final parts = <String>[];
  var currentPart = '';
  final lines = content.split('\n');

  for (final line in lines) {
    final candidate = '$currentPart$line\n';
    if (candidate.length > maxSize && currentPart.isNotEmpty) {
      final doubleNewlineIndex = currentPart.lastIndexOf('\n\n');
      if (doubleNewlineIndex > (maxSize * 0.3).round()) {
        final beforeSplit = currentPart.substring(0, doubleNewlineIndex);
        final afterSplit = '${currentPart.substring(doubleNewlineIndex)}$line\n';

        if (beforeSplit.isNotEmpty) {
          parts.add(beforeSplit);
        }
        currentPart = afterSplit;
      } else {
        currentPart = candidate;
      }
    } else {
      currentPart = candidate;
    }
  }

  if (currentPart.isNotEmpty) {
    parts.add(currentPart);
  }

  return parts;
}

bool requiresSecondPassRebalanceImpl(List<String> parts, int maxSize) {
  if (parts.isEmpty) return false;
  if (parts.any((p) => p.length > maxSize)) return true;
  if (parts.length < 2) return false;

  final sizes = parts.map((p) => p.length).toList()..sort();
  final smallest = sizes.first;
  final largest = sizes.last;
  return smallest * 2 < largest;
}

List<String> secondPassRebalanceByParagraphBoundariesImpl(
  String content,
  int maxSize,
) {
  final paragraphBlocks = splitIntoParagraphBlocksImpl(content);
  if (paragraphBlocks.length <= 1) {
    return forceSplitByLineBoundariesImpl(content, maxSize);
  }

  final totalLength = content.length;
  final minPartCount = (totalLength / maxSize).ceil();
  final targetSize = (totalLength / minPartCount).ceil();
  final softLimit = targetSize > maxSize ? maxSize : targetSize;

  return packBlocksIntoPartsImpl(
    paragraphBlocks,
    softLimit: softLimit,
    hardLimit: maxSize,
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

List<String> forceSplitByLineBoundariesImpl(String content, int maxSize) {
  final lineBlocks = splitIntoLineBlocksImpl(content);
  return packBlocksIntoPartsImpl(
    lineBlocks,
    softLimit: maxSize,
    hardLimit: maxSize,
  );
}

List<String> packBlocksIntoPartsImpl(
  List<String> blocks, {
  required int softLimit,
  required int hardLimit,
}) {
  if (blocks.isEmpty) return const [];

  final parts = <String>[];
  final buffer = StringBuffer();
  var currentLength = 0;

  void flush() {
    if (currentLength == 0) return;
    parts.add(buffer.toString());
    buffer.clear();
    currentLength = 0;
  }

  for (final block in blocks) {
    if (block.length > hardLimit) {
      flush();
      parts.addAll(forceSplitLongTextImpl(block, hardLimit));
      continue;
    }

    final exceedsSoft = currentLength > 0 && currentLength + block.length > softLimit;
    final exceedsHard = currentLength > 0 && currentLength + block.length > hardLimit;
    if (exceedsSoft || exceedsHard) {
      flush();
    }

    buffer.write(block);
    currentLength += block.length;
  }

  flush();

  while (parts.length >= 2) {
    final last = parts.last;
    final secondLast = parts[parts.length - 2];
    final isTinyTail = last.length < (softLimit * 0.5).round();
    final canMergeIntoPrevious = secondLast.length + last.length <= hardLimit;
    if (!isTinyTail || !canMergeIntoPrevious) {
      break;
    }
    parts[parts.length - 2] = secondLast + last;
    parts.removeLast();
  }

  return parts;
}

List<String> forceSplitLongTextImpl(String text, int maxSize) {
  if (text.length <= maxSize) return [text];

  final parts = <String>[];
  var start = 0;
  while (start < text.length) {
    final end = (start + maxSize > text.length) ? text.length : start + maxSize;
    parts.add(text.substring(start, end));
    start = end;
  }
  return parts;
}
