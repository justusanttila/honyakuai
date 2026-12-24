import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import '../book_input_parser.dart';
import '../../../books/data/book_image_store.dart';
import '../../../translation_file/domain/translation_file.dart';
import 'pdf_pictures.dart';
import 'pdf_text.dart';

/// Reads the characters of the PDF at [path] with PDFium, the PDF engine of
/// Chrome. It runs for seconds on a long book, so it belongs in an isolate,
/// and only one at a time: PDFium can't be used from two at once.
///
/// [check] gets the text before the pictures are read, and may throw.
PdfText readPdf(String path, {void Function(PdfText text)? check}) {
  final pdfium = getPdfium()..FPDF_InitLibrary();
  return using((arena) {
    // From memory, as PDFium can't open every path Windows allows.
    final bytes = File(path).readAsBytesSync();
    final data = arena<Uint8>(bytes.length);
    data.asTypedList(bytes.length).setAll(0, bytes);
    final document = pdfium.FPDF_LoadMemDocument64(
      data.cast(),
      bytes.length,
      nullptr,
    );
    if (document == nullptr) {
      throw UnreadableBookException(
        pdfium.FPDF_GetLastError() == FPDF_ERR_PASSWORD
            ? 'This PDF is locked with a password.'
            : 'This PDF is damaged and can\'t be opened.',
      );
    }
    try {
      return _Reader(pdfium, document, arena).read(check);
    } finally {
      pdfium.FPDF_CloseDocument(document);
    }
  });
}

class _Reader {
  _Reader(this.pdfium, this.document, this.arena)
    : box = arena<FS_RECTF>(),
      flags = arena<Int>(),
      finder = PdfPictures(pdfium, document, arena);

  final PDFium pdfium;
  final FPDF_DOCUMENT document;
  final Arena arena;
  final Pointer<FS_RECTF> box;
  final Pointer<Int> flags;
  final PdfPictures finder;

  static const _nameLength = 256;
  late final _name = arena<Uint8>(_nameLength);

  PdfText read(void Function(PdfText text)? check) {
    var places = <List<PdfPicturePlace>>[];
    final pages = [
      for (var i = 0; i < pdfium.FPDF_GetPageCount(document); i++)
        _page(i, places),
    ];
    final outline = _outline();
    final title = _meta('Title');
    final author = _meta('Author');
    check?.call(
      PdfText(pages: pages, outline: outline, title: title, author: author),
    );
    FilePicture? cover;
    places = PdfPictures.withoutOrnaments(places);
    for (final (i, onPage) in places.indexed) {
      final shown = _picturesOf(i, pages[i], onPage);
      if (i == 0) cover = shown.cover;
      pages[i] = PdfPageText(
        width: pages[i].width,
        height: pages[i].height,
        chars: pages[i].chars,
        pictures: shown.pictures,
      );
    }
    return PdfText(
      pages: pages,
      outline: outline,
      cover: cover,
      title: title,
      author: author,
    );
  }

  /// The pictures at [places] on page [index]. A page of a scanned book
  /// whose text was recognised is a picture too, behind that text; it is
  /// left out.
  ({FilePicture? cover, List<PdfPicture> pictures}) _picturesOf(
    int index,
    PdfPageText page,
    List<PdfPicturePlace> places,
  ) {
    FilePicture? cover;
    final pictures = <PdfPicture>[];
    if (places.isEmpty) return (cover: null, pictures: pictures);
    final letters = page.chars.where((c) => !c.isSpace).length;
    final loaded = pdfium.FPDF_LoadPage(document, index);
    if (loaded == nullptr) return (cover: null, pictures: pictures);
    try {
      double shareOf(PdfPicturePlace place) =>
          place.box.width * place.box.height / (page.width * page.height);
      final shown = PdfPictures.joined(
        [
          for (final place in places)
            if (index == 0 || letters <= 60 || shareOf(place) <= 0.7) place,
        ],
        width: page.width,
        height: page.height,
      );
      for (final place in shown) {
        final box = place.box;
        final isCover = index == 0 && cover == null && shareOf(place) > 0.3;
        final read = finder.read(loaded, place);
        if (read == null) continue;
        final number = '${index + 1}'.padLeft(4, '0');
        final name = isCover ? 'cover' : 'p$number-${pictures.length + 1}';
        final picture = FilePicture(
          path: 'pictures/$name${BookImageStore.extensionOf(read.mediaType)}',
          mediaType: read.mediaType,
          bytes: read.bytes,
        );
        if (isCover) {
          cover = picture;
          continue;
        }
        pictures.add(
          PdfPicture(
            picture,
            left: box.left,
            // The rectangle counts upwards, as a PDF does.
            top: page.height - box.bottom,
            right: box.right,
            bottom: page.height - box.top,
          ),
        );
      }
    } finally {
      pdfium.FPDF_ClosePage(loaded);
    }
    return (cover: cover, pictures: pictures);
  }

  /// The text of page [index]; where its pictures are goes to [places].
  PdfPageText _page(int index, List<List<PdfPicturePlace>> places) {
    final page = pdfium.FPDF_LoadPage(document, index);
    if (page == nullptr) {
      places.add(const []);
      return const PdfPageText(width: 0, height: 0, chars: []);
    }
    places.add(finder.placesOn(page));
    final text = pdfium.FPDFText_LoadPage(page);
    try {
      final height = pdfium.FPDF_GetPageHeightF(page);
      return PdfPageText(
        width: pdfium.FPDF_GetPageWidthF(page),
        height: height,
        chars: text == nullptr ? const [] : _chars(text, height),
      );
    } finally {
      if (text != nullptr) pdfium.FPDFText_ClosePage(text);
      pdfium.FPDF_ClosePage(page);
    }
  }

  List<PdfChar> _chars(FPDF_TEXTPAGE text, double height) {
    final chars = <PdfChar>[];
    final italics = <int, bool>{};
    final count = pdfium.FPDFText_CountChars(text);
    for (var i = 0; i < count; i++) {
      // Spaces and line ends PDFium guesses at; the layout does that.
      if (pdfium.FPDFText_IsGenerated(text, i) == 1) continue;
      if (pdfium.FPDFText_GetLooseCharBox(text, i, box) == 0) continue;
      // In a font set down the page, the width comes out many times too
      // large; its characters are square.
      final em = box.ref.top - box.ref.bottom;
      final width = box.ref.right - box.ref.left;
      final code = pdfium.FPDFText_GetUnicode(text, i);
      final object = pdfium.FPDFText_GetTextObject(text, i);
      final angle = pdfium.FPDFText_GetCharAngle(text, i);
      chars.add(
        PdfChar(
          pdfium.FPDFText_HasUnicodeMapError(text, i) == 1 ? 0xFFFD : code,
          left: box.ref.left,
          top: height - box.ref.top,
          right: box.ref.left + (width > em * 4 ? em : width),
          bottom: height - box.ref.bottom,
          isTurned: cos(angle) < 0.8,
          // Letters slanted to pass for italics have an angle too, more than
          // a page scanned askew.
          isItalic:
              (italics[object.address] ??= _isItalic(text, i)) ||
              cos(angle) > 0.8 && sin(angle).abs() > 0.15,
        ),
      );
    }
    return chars;
  }

  bool _isItalic(FPDF_TEXTPAGE text, int index) {
    final length = pdfium.FPDFText_GetFontInfo(
      text,
      index,
      _name.cast(),
      _nameLength,
      flags,
    );
    if (length == 0) return false;
    if (flags.value & 0x40 != 0) return true;
    final name = String.fromCharCodes(
      _name.asTypedList(length > _nameLength ? _nameLength : length),
    );
    return RegExp(
      'Italic|Oblique|-(?:Cn)?It',
      caseSensitive: false,
    ).hasMatch(name);
  }

  List<PdfBookmark> _outline() {
    final out = <PdfBookmark>[];
    void visit(FPDF_BOOKMARK first, int level) {
      // A damaged outline can run in circles.
      for (
        var mark = first;
        mark != nullptr && level < 8 && out.length < 5000;
        mark = pdfium.FPDFBookmark_GetNextSibling(document, mark)
      ) {
        var dest = pdfium.FPDFBookmark_GetDest(document, mark);
        if (dest == nullptr) {
          final action = pdfium.FPDFBookmark_GetAction(mark);
          if (action != nullptr) {
            dest = pdfium.FPDFAction_GetDest(document, action);
          }
        }
        final page = dest == nullptr
            ? -1
            : pdfium.FPDFDest_GetDestPageIndex(document, dest);
        final title = _utf16(
          (buffer, length) =>
              pdfium.FPDFBookmark_GetTitle(mark, buffer, length),
        );
        if (page >= 0 && title != null) {
          out.add(PdfBookmark(title, page: page, level: level));
        }
        visit(pdfium.FPDFBookmark_GetFirstChild(document, mark), level + 1);
      }
    }

    visit(pdfium.FPDFBookmark_GetFirstChild(document, nullptr), 1);
    return out;
  }

  String? _meta(String tag) {
    final name = tag.toNativeUtf8(allocator: arena).cast<Char>();
    return _utf16(
      (buffer, length) =>
          pdfium.FPDF_GetMetaText(document, name, buffer, length),
    );
  }

  /// A text PDFium writes to a buffer, after saying how long it is.
  String? _utf16(int Function(Pointer<Void> buffer, int length) write) {
    final length = write(nullptr, 0);
    if (length <= 2) return null;
    final buffer = arena<Uint16>(length ~/ 2);
    write(buffer.cast(), length);
    final text = String.fromCharCodes(
      buffer.asTypedList(length ~/ 2 - 1),
    ).replaceAll(RegExp(r'[\u0000-\u001f\s]+'), ' ').trim();
    return text.isEmpty ? null : text;
  }
}
