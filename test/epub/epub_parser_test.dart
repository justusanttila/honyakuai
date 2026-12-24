import 'package:epubx/epubx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/epub/domain/services/epub_parser.dart';

/// An EPUB 3 of [pages] by their addresses, with [nav] as its contents page.
EpubBook _book(Map<String, String> pages, {required String nav}) {
  final all = {'nav.xhtml': nav, ...pages};
  return EpubBook()
    ..Content = (EpubContent()
      ..Html = {
        for (final MapEntry(:key, :value) in all.entries)
          key: EpubTextContentFile()
            ..FileName = Uri.decodeFull(key)
            ..Content = value,
      })
    ..Schema = (EpubSchema()
      ..Package = (EpubPackage()
        ..Manifest = (EpubManifest()
          ..Items = [
            for (final href in all.keys)
              EpubManifestItem()
                ..Id = href
                ..Href = href
                ..MediaType = 'application/xhtml+xml'
                ..Properties = href == 'nav.xhtml' ? 'nav scripted' : null,
          ])
        ..Spine = (EpubSpine()
          ..Items = [
            for (final href in pages.keys) EpubSpineItemRef()..IdRef = href,
          ])));
}

void main() {
  Future<List<String>> titles(EpubBook book) async => [
    for (final c in await EpubParser(book: book).extractChapters()) c.title,
  ];
  const page = '<html><body><p>本文。</p></body></html>';

  test('a chapter is named by its own entry in the contents', () async {
    final book = _book(
      {'c1.xhtml': page, 'c2.xhtml': page},
      nav: '''
<nav epub:type="toc"><ol>
  <li><a href="c1.xhtml">第一章</a><ol><li><a href="c1.xhtml#s2">その二</a></li></ol></li>
  <li><a href="c2.xhtml">第二章</a></li>
</ol></nav>
<nav epub:type="page-list"><a href="c1.xhtml#p9">9</a><a href="c2.xhtml#p20">20</a></nav>
<nav epub:type="landmarks"><a epub:type="bodymatter" href="c1.xhtml">本文</a></nav>''',
    );
    expect(await titles(book), ['第一章', '第二章']);
  });

  test('a page listed before the contents doesn\'t name a chapter', () async {
    final book = _book(
      {'c1.xhtml': page},
      nav: '''
<nav epub:type="landmarks"><a href="c1.xhtml">本文</a></nav>
<nav epub:type="toc"><a href="c1.xhtml">第一章</a></nav>''',
    );
    expect(await titles(book), ['第一章']);
  });

  test('a title with markup and entities is read as it shows', () async {
    final book = _book(
      {
        'c1.xhtml': '<html><body><h1>剣 &amp; 魔法</h1><p>本文。</p></body></html>',
        '%E7%AB%A0.xhtml': page,
      },
      nav: '''
<nav epub:type="toc">
  <a href="c1.xhtml"><span>剣 &amp; 魔法</span></a>
  <a href="章.xhtml">第二章</a>
</nav>''',
    );
    final chapters = await EpubParser(book: book).extractChapters();
    expect(chapters.map((c) => c.title), ['剣 & 魔法', '第二章']);
    // It isn't in the text a second time.
    expect(chapters.first.htmlContent, isNot(contains('魔法')));
  });
}
