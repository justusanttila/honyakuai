import 'dart:io';
import '../lib/features/epub/domain/services/epub_exporter_refactored.dart';

void main() async {
  final bytes = EpubExporterRefactored.buildFromScratch(
    title: 'Structure Test Export',
    author: 'AI Novel Translator',
    language: 'en',
    chapters: [
      TranslatedChapterLite(
        title: 'Prologue',
        html:
            '<p>This is the prologue content with <strong>formatting</strong>.</p>',
        originalFilename: 'prologue.xhtml',
      ),
      TranslatedChapterLite(
        title: 'Chapter 1: The Beginning',
        html: '<p>First chapter content here.</p><p>Second paragraph.</p>',
        originalFilename: 'chapter001.xhtml',
      ),
      TranslatedChapterLite(
        title: 'Chapter 2: The Journey',
        html: '<p>Second chapter with more text.</p>',
        originalFilename: 'chapter002.xhtml',
      ),
    ],
  );
  if (bytes == null) {
    print('No bytes produced');
    return;
  }
  const out = 'test_structure_fixed.epub';
  await File(out).writeAsBytes(bytes);
  print('Wrote: $out (${bytes.length} bytes)');
  print('\\nTo validate EPUB structure:');
  print('1. Rename to .zip and extract');
  print('2. Check for mimetype file at root');
  print('3. Check for META-INF/container.xml');
  print(
      '4. Verify content files (xhtml, style, toc.ncx, navigation.xhtml) are at root level');
  print('5. Open in Calibre or epubcheck');
}
