import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:epubx/epubx.dart';
// epubx leaves this one out of what it exports.
// ignore: implementation_imports
import 'package:epubx/src/schema/opf/epub_metadata_meta.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../../../core/utils/escaped_path.dart';

/// Reads the EPUB in [bytes]: what its package says, its pages and its
/// pictures.
///
/// epubx's own reader gives up on a whole book for a slip anywhere in it: a
/// contents page it doesn't recognise, a cover it can't find, a file that is
/// listed but missing. Reading apps open such books, so this one takes what
/// is there. It throws only when the file is no EPUB or is locked.
Future<EpubBook> readEpub(List<int> bytes) async {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('The file is not an EPUB, or it is damaged');
  }
  return _EpubFile(archive).read();
}

class _EpubFile {
  _EpubFile(this.archive) {
    for (final file in archive.files) {
      if (!file.isFile) continue;
      _byName.putIfAbsent(file.name, () => file);
      _byLowerName.putIfAbsent(file.name.toLowerCase(), () => file);
    }
  }

  final Archive archive;
  final _byName = <String, ArchiveFile>{};
  final _byLowerName = <String, ArchiveFile>{};

  /// The folder of the package document, which its paths start from.
  late final String _folder;

  EpubBook read() {
    final packagePath = _packagePath();
    _folder = p.posix.dirname(packagePath);
    final package = _xml(packagePath);
    if (package == null) {
      throw const FormatException('The EPUB’s list of contents is missing');
    }
    final metadata = _metadata(_children(package, 'metadata').firstOrNull);
    final manifest = <EpubManifestItem>[
      for (final list in _children(package, 'manifest'))
        for (final item in _children(list, 'item'))
          if ((item.getAttribute('href') ?? '').isNotEmpty)
            EpubManifestItem()
              ..Id = item.getAttribute('id') ?? ''
              ..Href = item.getAttribute('href')
              ..MediaType = item.getAttribute('media-type') ?? ''
              ..Properties = item.getAttribute('properties'),
    ];
    final spine = _children(package, 'spine').firstOrNull;
    final titles = metadata.Titles!;
    final authors = [
      for (final creator in metadata.Creators!) creator.Creator!,
    ];
    return EpubBook()
      ..Title = titles.firstOrNull
      ..AuthorList = authors
      ..Author = authors.isEmpty ? null : authors.join(', ')
      ..Content = _content(manifest)
      ..Schema = (EpubSchema()
        ..ContentDirectoryPath = _folder == '.' ? '' : _folder
        ..Package = (EpubPackage()
          ..Version = (package.getAttribute('version') ?? '').startsWith('2')
              ? EpubVersion.Epub2
              : EpubVersion.Epub3
          ..Metadata = metadata
          ..Manifest = (EpubManifest()..Items = manifest)
          ..Spine = (EpubSpine()
            ..TableOfContents = spine?.getAttribute('toc')
            ..Items = [
              if (spine != null)
                for (final item in _children(spine, 'itemref'))
                  EpubSpineItemRef()
                    ..IdRef = item.getAttribute('idref')
                    ..IsLinear = item.getAttribute('linear') != 'no',
            ])
          ..Guide = (EpubGuide()
            ..Items = [
              for (final guide in _children(package, 'guide'))
                for (final item in _children(guide, 'reference'))
                  EpubGuideReference()
                    ..Type = item.getAttribute('type')
                    ..Title = item.getAttribute('title')
                    ..Href = item.getAttribute('href'),
            ]))
        ..Navigation = _navigation(manifest, spine?.getAttribute('toc')));
  }

  String _packagePath() {
    final named = _xml('META-INF/container.xml')?.descendantElements
        .where((e) => e.localName == 'rootfile')
        .map((e) => e.getAttribute('full-path') ?? '')
        .where((path) => path.isNotEmpty)
        .firstOrNull;
    final path =
        named ??
        _byName.keys
            .where((name) => name.toLowerCase().endsWith('.opf'))
            .firstOrNull;
    if (path == null) {
      throw const FormatException('The file is not an EPUB');
    }
    return path;
  }

  static EpubMetadata _metadata(XmlElement? element) {
    Iterable<String> texts(String name) => element == null
        ? const []
        : element.descendantElements
              .where((e) => e.localName == name)
              .map((e) => e.innerText.replaceAll(RegExp(r'\s+'), ' ').trim())
              .where((text) => text.isNotEmpty);
    return EpubMetadata()
      ..Titles = texts('title').toList()
      ..Creators = [
        for (final name in texts('creator'))
          EpubMetadataCreator()..Creator = name,
      ]
      ..Languages = texts('language').toList()
      ..MetaItems = [
        if (element != null)
          for (final meta in element.descendantElements)
            if (meta.localName == 'meta')
              EpubMetadataMeta()
                ..Name = meta.getAttribute('name')
                ..Property = meta.getAttribute('property')
                ..Content = meta.getAttribute('content') ?? meta.innerText,
      ];
  }

  /// The pages and pictures, by their paths as the package writes them.
  EpubContent _content(List<EpubManifestItem> manifest) {
    final content = EpubContent()
      ..Html = {}
      ..Css = {}
      ..Images = {}
      ..Fonts = {}
      ..AllFiles = {};
    final locked = _locked();
    for (final item in manifest) {
      final href = item.Href!;
      final type = item.MediaType!.toLowerCase();
      final isPage = type == 'application/xhtml+xml' || type == 'text/html';
      if (!isPage && !type.startsWith('image/')) continue;
      final path = _pathOf(href);
      final file = _find(path);
      if (file == null) continue;
      if (isPage) {
        if (locked.contains(path)) {
          throw const FormatException(
            'The EPUB is locked by the shop it is from (DRM), so its text '
            'can’t be read',
          );
        }
        content.AllFiles![href] = content.Html![href] = EpubTextContentFile()
          ..FileName = unescapedPath(href)
          ..ContentMimeType = item.MediaType
          ..ContentType = EpubContentType.XHTML_1_1
          ..Content = _textOf(file);
      } else {
        content.AllFiles![href] = content.Images![href] = EpubByteContentFile()
          ..FileName = unescapedPath(href)
          ..ContentMimeType = item.MediaType
          ..Content = file.content as List<int>;
      }
    }
    return content;
  }

  /// The files that are encrypted. Many books have only their fonts so,
  /// which nobody needs here.
  Set<String> _locked() => {
    for (final element
        in _xml('META-INF/encryption.xml')?.descendantElements ??
            const <XmlElement>[])
      if (element.localName == 'CipherReference')
        unescapedPath(element.getAttribute('URI') ?? ''),
  };

  /// An EPUB 2's table of contents (`toc.ncx`), which EPUB 3s often carry
  /// too for older readers. Its addresses are made to start from the
  /// package's folder, as the manifest's do.
  EpubNavigation? _navigation(List<EpubManifestItem> manifest, String? id) {
    const ncx = 'application/x-dtbncx+xml';
    final item =
        manifest.where((i) => id != null && i.Id == id).firstOrNull ??
        manifest.where((i) => i.MediaType == ncx).firstOrNull ??
        manifest
            .where((i) => i.Href!.toLowerCase().endsWith('.ncx'))
            .firstOrNull;
    if (item == null) return null;
    final XmlElement? root;
    try {
      root = _xml(_pathOf(item.Href!));
    } on XmlException {
      return null;
    }
    if (root == null) return null;
    final folder = p.posix.dirname(item.Href!);

    List<EpubNavigationPoint> pointsIn(XmlElement parent) => [
      for (final point in _children(parent, 'navPoint'))
        EpubNavigationPoint()
          ..Id = point.getAttribute('id')
          ..NavigationLabels = [
            for (final label in _children(point, 'navLabel'))
              EpubNavigationLabel()
                ..Text = label.innerText.replaceAll(RegExp(r'\s+'), ' ').trim(),
          ]
          ..Content = (EpubNavigationContent()
            ..Source = switch (_children(
              point,
              'content',
            ).firstOrNull?.getAttribute('src')) {
              null || '' => null,
              final src => p.posix.normalize(p.posix.join(folder, src)),
            })
          ..ChildNavigationPoints = pointsIn(point),
    ];

    return EpubNavigation()
      ..NavMap = (EpubNavigationMap()
        ..Points = [
          for (final map in _children(root, 'navMap')) ...pointsIn(map),
        ]);
  }

  static Iterable<XmlElement> _children(XmlElement parent, String name) =>
      parent.childElements.where((e) => e.localName == name);

  String _pathOf(String href) =>
      p.posix.normalize(p.posix.join(_folder, unescapedPath(href)));

  ArchiveFile? _find(String path) =>
      _byName[path] ?? _byLowerName[path.toLowerCase()];

  XmlElement? _xml(String path) {
    final file = _find(path);
    return file == null
        ? null
        : XmlDocument.parse(_textOf(file).trimLeft()).rootElement;
  }

  static String _textOf(ArchiveFile file) =>
      utf8.decode(file.content as List<int>, allowMalformed: true);
}
