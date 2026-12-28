import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/epub/domain/services/epub_file.dart';
import 'package:honyakuai/features/epub/domain/services/epub_parser.dart';

const _page = '<html><body><p>本文。</p></body></html>';

/// An EPUB with the given parts of its package, and [files] by their names
/// in the archive.
List<int> _epub({
  String version = '2.0',
  String folder = 'OEBPS/',
  String metadata = '<dc:title>本</dc:title><dc:creator>作者</dc:creator>',
  required String manifest,
  required String spine,
  String spineAttributes = '',
  required Map<String, String> files,
}) {
  final archive = Archive();
  void add(String name, String text) {
    final bytes = utf8.encode(text);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add(
    'META-INF/container.xml',
    '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="${folder}content.opf"/></rootfiles>'
        '</container>',
  );
  add(
    '${folder}content.opf',
    '<package xmlns="http://www.idpf.org/2007/opf" version="$version">'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">$metadata'
        '</metadata><manifest>$manifest</manifest>'
        '<spine $spineAttributes>$spine</spine></package>',
  );
  files.forEach(add);
  return ZipEncoder().encode(archive)!;
}

String _item(String id, String href, {String? type, String? properties}) =>
    '<item id="$id" href="$href" '
    'media-type="${type ?? 'application/xhtml+xml'}"'
    '${properties == null ? '' : ' properties="$properties"'}/>';

const _ncx = 'application/x-dtbncx+xml';

String _navPoint(String title, String src, [String inside = '']) =>
    '<navPoint><navLabel><text>$title</text></navLabel>'
    '<content src="$src"/>$inside</navPoint>';

String _ncxOf(String points) =>
    '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/">'
    '<navMap>$points</navMap></ncx>';

void main() {
  Future<List<String>> titles(List<int> bytes) async {
    final book = await readEpub(bytes);
    return [
      for (final c in await EpubParser(book: book).extractChapters()) c.title,
    ];
  }

  test('an EPUB 2 has its chapter titles from its table of contents', () async {
    final bytes = _epub(
      manifest:
          _item('toc', 'nav/toc.ncx', type: _ncx) +
          _item('c1', 'Text/c1.xhtml') +
          _item('c2', 'Text/%E7%AB%A0.xhtml') +
          _item('c3', 'Text/c3.xhtml'),
      spineAttributes: 'toc="toc"',
      spine: '<itemref idref="c1"/><itemref idref="c2"/><itemref idref="c3"/>',
      files: {
        'OEBPS/nav/toc.ncx': _ncxOf(
          _navPoint(
                '第一章 剣 &amp; 魔法',
                '../Text/c1.xhtml',
                _navPoint('その二', '../Text/c1.xhtml#s2'),
              ) +
              _navPoint(
                '第二部',
                '../Text/none.xhtml',
                _navPoint('第二章', '../Text/%E7%AB%A0.xhtml#top'),
              ),
        ),
        'OEBPS/Text/c1.xhtml': _page,
        'OEBPS/Text/章.xhtml': _page,
        'OEBPS/Text/c3.xhtml': _page,
      },
    );
    expect(await titles(bytes), ['第一章 剣 & 魔法', '第二章', '']);
  });

  test('slips that reading apps look past don\'t refuse a book', () async {
    final books = {
      'no table of contents': _epub(
        manifest: _item('c1', 'c1.xhtml'),
        spine: '<itemref idref="c1"/>',
        files: {'OEBPS/c1.xhtml': _page},
      ),
      'an EPUB 3 with more said of its contents page': _epub(
        version: '3.0',
        manifest:
            _item('nav', 'nav.xhtml', properties: 'nav scripted') +
            _item('c1', 'c1.xhtml'),
        spine: '<itemref idref="c1"/>',
        files: {'OEBPS/nav.xhtml': '<nav></nav>', 'OEBPS/c1.xhtml': _page},
      ),
      'a package at the top of the file': _epub(
        version: '3.0',
        folder: '',
        manifest:
            _item('nav', 'nav.xhtml', properties: 'nav') +
            _item('c1', 'c1.xhtml'),
        spine: '<itemref idref="c1"/>',
        files: {
          'nav.xhtml': '<html><head/><body><nav><ol/></nav></body></html>',
          'c1.xhtml': _page,
        },
      ),
      'files that are listed but missing': _epub(
        version: '3.1',
        metadata: '<meta name="cover" content="gone"/>',
        manifest:
            _item('c1', 'c1.xhtml') +
            _item('c2', 'c2.xhtml') +
            _item('css', 'a.css', type: 'text/css'),
        spine: '<itemref idref="c1"/><itemref idref="c2"/>',
        files: {'OEBPS/c1.xhtml': _page},
      ),
    };
    for (final MapEntry(key: name, value: bytes) in books.entries) {
      expect(await titles(bytes), [''], reason: name);
    }
  });

  test('WebP pictures come along, also as the cover', () async {
    final book = await readEpub(
      _epub(
        metadata: '<dc:title>本</dc:title><meta name="cover" content="pic"/>',
        manifest:
            _item('c1', 'c1.xhtml') +
            _item('pic', 'front.webp', type: 'image/webp') +
            _item('pic2', 'b.jpg', type: 'image/jpg'),
        spine: '<itemref idref="c1"/>',
        files: {
          'OEBPS/c1.xhtml': _page,
          'OEBPS/front.webp': 'w',
          'OEBPS/b.jpg': 'j',
        },
      ),
    );
    expect(book.Content!.Images!.keys, ['front.webp', 'b.jpg']);
    expect(BookImageStore.epubCoverOf(book), 'front.webp');
  });

  test('a locked book and a file that is no EPUB are refused', () async {
    List<int> withLocked(String path) => _epub(
      manifest: _item('c1', 'c1.xhtml'),
      spine: '<itemref idref="c1"/>',
      files: {
        'OEBPS/c1.xhtml': _page,
        'META-INF/encryption.xml':
            '<encryption><CipherReference URI="$path"/></encryption>',
      },
    );
    // Many books have only their fonts encrypted.
    expect(await titles(withLocked('OEBPS/font.otf')), ['']);
    for (final bytes in [
      withLocked('OEBPS/c1.xhtml'),
      utf8.encode('text'),
      ZipEncoder().encode(Archive())!,
    ]) {
      await expectLater(readEpub(bytes), throwsFormatException);
    }
  });

  test('the title and all the authors are read', () async {
    final book = await readEpub(
      _epub(
        metadata:
            '<dc:title> 本\n </dc:title><dc:creator>甲</dc:creator>'
            '<dc:creator>乙</dc:creator>',
        manifest: '',
        spine: '',
        files: const {},
      ),
    );
    expect(book.Title, '本');
    expect(book.Author, '甲, 乙');
  });
}
