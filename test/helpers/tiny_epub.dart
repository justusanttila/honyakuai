import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

/// A small EPUB 2 with two chapters, written to [path]: chapter one shows
/// `Images/pic.png` ([picture] bytes), as a light novel shows an
/// illustration. With [cover], it also carries `Images/front.jpg` named as
/// its cover by an EPUB 2 `<meta name="cover">`. [title] tells several
/// books apart, as a series doesn't hold two books of one title.
/// [secondType] is the kind of page the second one says it is (`epub:type`).
Future<File> writeTinyEpub(
  String path, {
  String title = '小さな本',
  List<int> picture = const [1, 2, 3],
  List<int>? cover,
  String secondType = '',
}) async {
  final archive = Archive();
  void add(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
  void text(String name, String content) => add(name, utf8.encode(content));

  text('mimetype', 'application/epub+zip');
  text('META-INF/container.xml', '''<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''');
  text('OEBPS/content.opf', '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>$title</dc:title>
    <dc:creator>作者</dc:creator>
    <dc:language>ja</dc:language>
    <dc:identifier id="id">tiny</dc:identifier>${cover == null ? '' : '\n    <meta name="cover" content="front"/>'}
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="c1" href="Text/c1.xhtml" media-type="application/xhtml+xml"/>
    <item id="c2" href="Text/c2.xhtml" media-type="application/xhtml+xml"/>
    <item id="pic" href="Images/pic.png" media-type="image/png"/>${cover == null ? '' : '\n    <item id="front" href="Images/front.jpg" media-type="image/jpeg"/>'}
  </manifest>
  <spine toc="ncx">
    <itemref idref="c1"/>
    <itemref idref="c2"/>
  </spine>
</package>''');
  text('OEBPS/toc.ncx', '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="tiny"/></head>
  <docTitle><text>小さな本</text></docTitle>
  <navMap>
    <navPoint id="n1" playOrder="1"><navLabel><text>第一章</text></navLabel><content src="Text/c1.xhtml"/></navPoint>
    <navPoint id="n2" playOrder="2"><navLabel><text>第二章</text></navLabel><content src="Text/c2.xhtml"/></navPoint>
  </navMap>
</ncx>''');
  String chapter(String title, String body) =>
      '''<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>$title</title></head>
<body><h1>$title</h1>$body</body></html>''';
  text(
    'OEBPS/Text/c1.xhtml',
    chapter(
      '第一章',
      '<p>朝が来た。</p><p><img src="../Images/pic.png" alt=""/></p><p>${'彼は歩いた。' * 40}</p>',
    ),
  );
  text(
    'OEBPS/Text/c2.xhtml',
    chapter(
      '第二章',
      '<section epub:type="$secondType"><p>${'夜が来た。' * 40}</p></section>',
    ),
  );
  add('OEBPS/Images/pic.png', picture);
  if (cover != null) add('OEBPS/Images/front.jpg', cover);

  final file = File(path);
  await file.writeAsBytes(ZipEncoder().encode(archive)!);
  return file;
}
