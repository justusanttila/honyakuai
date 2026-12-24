import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/input_style_registry.dart';
import 'package:honyakuai/features/input/domain/epub_input_parser.dart';
import 'package:honyakuai/features/input/domain/pdf/pdf_input_parser.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/input/domain/text/text_input_parser.dart';

void main() {
  group('InputStyleRegistry', () {
    test('all returns at least two parsers', () {
      expect(InputStyleRegistry.all.length, greaterThanOrEqualTo(2));
    });

    test('all list is unmodifiable', () {
      expect(
        () => InputStyleRegistry.all.add(EpubInputParser()),
        throwsUnsupportedError,
      );
    });

    // ── findById ────────────────────────────────────────────────────────────

    group('findById', () {
      test('finds epub parser by id', () {
        final p = InputStyleRegistry.findById('epub');
        expect(p, isA<EpubInputParser>());
      });

      test('finds syosetu_html parser by id', () {
        final p = InputStyleRegistry.findById('syosetu_html');
        expect(p, isA<SyosetuHtmlParser>());
      });

      test('returns null for unknown id', () {
        expect(InputStyleRegistry.findById('unknown_format'), isNull);
      });
    });

    // ── findForFile ──────────────────────────────────────────────────────────

    group('findForFile', () {
      test('finds epub parser for .epub file', () {
        final p = InputStyleRegistry.findForFile('path/to/novel.epub');
        expect(p, isA<EpubInputParser>());
      });

      test('finds syosetu_html parser for .html file', () {
        final p = InputStyleRegistry.findForFile('path/to/novel.html');
        expect(p, isA<SyosetuHtmlParser>());
      });

      test('finds text parser for .txt file', () {
        final p = InputStyleRegistry.findForFile('path/to/novel.txt');
        expect(p, isA<TextInputParser>());
      });

      test('finds PDF parser for .pdf file', () {
        final p = InputStyleRegistry.findForFile('path/to/novel.pdf');
        expect(p, isA<PdfInputParser>());
      });

      test('is case-insensitive for .EPUB', () {
        final p = InputStyleRegistry.findForFile('novel.EPUB');
        expect(p, isA<EpubInputParser>());
      });

      test('is case-insensitive for .HTML', () {
        final p = InputStyleRegistry.findForFile('novel.HTML');
        expect(p, isA<SyosetuHtmlParser>());
      });

      test('returns null for unsupported extension', () {
        expect(InputStyleRegistry.findForFile('novel.docx'), isNull);
      });

      test('returns null for file with no extension', () {
        expect(InputStyleRegistry.findForFile('novelfile'), isNull);
      });
    });

    test('only book files are imported, not saved web pages', () {
      expect(InputStyleRegistry.canImport('novel.EPUB'), isTrue);
      expect(InputStyleRegistry.canImport('n1234ab.html'), isFalse);
      expect(InputStyleRegistry.canImport('novel.txt'), isTrue);
      expect(InputStyleRegistry.importExtensions, [
        '.epub',
        '.txt',
        '.md',
        '.markdown',
        '.pdf',
      ]);
    });

    // ── displayNames ────────────────────────────────────────────────────────

    group('displayNames', () {
      test('contains entry for epub', () {
        expect(InputStyleRegistry.displayNames.containsKey('epub'), isTrue);
      });

      test('contains entry for syosetu_html', () {
        expect(
          InputStyleRegistry.displayNames.containsKey('syosetu_html'),
          isTrue,
        );
      });

      test('epub display name is EPUB', () {
        expect(InputStyleRegistry.displayNames['epub'], 'EPUB');
      });

      test('syosetu_html display name contains Syosetu', () {
        expect(
          InputStyleRegistry.displayNames['syosetu_html'],
          contains('Syosetu'),
        );
      });
    });
  });
}
