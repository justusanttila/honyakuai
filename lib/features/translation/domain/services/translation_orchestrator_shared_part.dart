part of 'translation_orchestrator.dart';

Future<EpubBook> loadEpubBookImpl(String epubPath) async {
  final file = File(epubPath);
  final bytes = await file.readAsBytes();
  return EpubReader.readBook(bytes);
}

Map<String, String> extractMetadataImpl(EpubBook book) {
  final title = book.Title ?? 'Unknown Title';
  final author = book.Author ?? 'Unknown Author';
  return {'title': title, 'author': author};
}

Future<EpubPreprocessResult> preprocessEpubForTranslationImpl(
  String epubPath, {
  bool oneChapterPerContentBatch = false,
  int maxBatchChars = 10000,
}) {
  return preprocessEpubInIsolate(
    epubPath: epubPath,
    oneChapterPerContentBatch: oneChapterPerContentBatch,
    maxBatchChars: maxBatchChars,
  );
}

(int?, int?) parseChapterPart(String chapterId) {
  final partMatch = RegExp(r'(?:ch_|chapter[-_])(\d+)_part_(\d+)').firstMatch(chapterId);
  if (partMatch != null) {
    final chapterIndex = int.parse(partMatch.group(1)!);
    final partNumber = int.parse(partMatch.group(2)!);
    return (chapterIndex, partNumber);
  }

  final chMatch = RegExp(r'ch_(\d+)').firstMatch(chapterId);
  if (chMatch != null) {
    return (int.parse(chMatch.group(1)!), null);
  }

  final chapterMatch = RegExp(r'chapter[-_](\d+)').firstMatch(chapterId);
  if (chapterMatch != null) {
    return (int.parse(chapterMatch.group(1)!), null);
  }

  if (chapterId.startsWith('front_')) {
    final frontMatch = RegExp(r'front_(\d+)').firstMatch(chapterId);
    if (frontMatch != null) {
      return (-(int.parse(frontMatch.group(1)!) + 1), null);
    }
    return (null, null);
  }

  return (null, null);
}

bool isMeaningfulMetadataTitle(String title) {
  final t = title.trim();
  if (t.isEmpty) return false;
  if (RegExp(r'^\d{1,2}$').hasMatch(t)) return false;
  return true;
}
