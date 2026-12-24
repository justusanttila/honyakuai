import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'pdf_picture_encoding.dart';

/// Where a picture is printed on a page, in points from the page's lower
/// left corner, and what is needed to read it.
class PdfPicturePlace {
  PdfPicturePlace._(
    this._image,
    this.box,
    this.pixels,
    this.isPlain,
    this._key,
  );

  /// The image itself, or null when several pieces make the picture.
  final int? _image;

  /// Left, bottom, right and top.
  final Rectangle<double> box;

  /// How many pixels it has to a point.
  final double pixels;

  /// Whether it stands on the page as it is kept in the file: upright, and
  /// not cut by the page's edge.
  final bool isPlain;

  /// The same for the same picture on another page.
  final String _key;
}

/// Finds the pictures printed on the pages of a PDF, and reads them.
///
/// A photo is taken out of the file as it is. Anything else (a drawing with
/// a mask, one turned or cut into strips) is drawn as the page shows it.
class PdfPictures {
  PdfPictures(this._pdfium, this._document, Arena arena)
    : _matrix = arena<FS_MATRIX>(),
      _floats = arena<Float>(4),
      _ints = arena<Int>(2),
      _sizes = arena<UnsignedInt>(2),
      _metadata = arena<FPDF_IMAGEOBJ_METADATA>(),
      _name = arena<Uint8>(_nameLength);

  final PDFium _pdfium;
  final FPDF_DOCUMENT _document;
  final Pointer<FS_MATRIX> _matrix;
  final Pointer<Float> _floats;
  final Pointer<Int> _ints;
  final Pointer<UnsignedInt> _sizes;
  final Pointer<FPDF_IMAGEOBJ_METADATA> _metadata;
  final Pointer<Uint8> _name;

  static const _nameLength = 64;

  /// The longest side of a picture that is drawn, in pixels.
  static const _longest = 2000;

  /// The places of all images on [page].
  List<PdfPicturePlace> placesOn(FPDF_PAGE page) {
    final width = _pdfium.FPDF_GetPageWidthF(page);
    final height = _pdfium.FPDF_GetPageHeightF(page);
    final turned = _pdfium.FPDFPage_GetRotation(page) != 0;
    final found = <PdfPicturePlace>[];

    void add(FPDF_PAGEOBJECT image, _Matrix? form) {
      if (_pdfium.FPDFPageObj_GetBounds(
            image,
            _floats,
            _floats + 1,
            _floats + 2,
            _floats + 3,
          ) ==
          0) {
        return;
      }
      var box = Rectangle.fromPoints(
        Point<double>(_floats[0], _floats[1]),
        Point<double>(_floats[2], _floats[3]),
      );
      if (form != null) box = form.boxOf(box);
      final area = box.width * box.height;
      if (area <= 0 ||
          _pdfium.FPDFImageObj_GetImagePixelSize(image, _sizes, _sizes + 1) ==
              0) {
        return;
      }
      final upright =
          _pdfium.FPDFPageObj_GetMatrix(image, _matrix) != 0 &&
          _matrix.ref.a > 0 &&
          _matrix.ref.d > 0 &&
          _matrix.ref.b.abs() < _matrix.ref.a * 0.01 &&
          _matrix.ref.c.abs() < _matrix.ref.d * 0.01;
      found.add(
        PdfPicturePlace._(
          image.address,
          box,
          sqrt(_sizes[0] * _sizes[1] / area),
          upright &&
              form == null &&
              !turned &&
              box.left > -width * 0.02 &&
              box.top > -height * 0.02 &&
              box.right < width * 1.02 &&
              box.bottom < height * 1.02,
          '${_sizes[0]}x${_sizes[1]}:${_sample(image)}',
        ),
      );
    }

    void visit(FPDF_PAGEOBJECT object, _Matrix? form, int depth) {
      switch (_pdfium.FPDFPageObj_GetType(object)) {
        case FPDF_PAGEOBJ_IMAGE:
          add(object, form);
        case FPDF_PAGEOBJ_FORM when depth < 5:
          if (_pdfium.FPDFPageObj_GetMatrix(object, _matrix) == 0) return;
          final own = _Matrix.of(_matrix.ref);
          final inner = form == null ? own : own.then(form);
          final count = _pdfium.FPDFFormObj_CountObjects(object);
          for (var i = 0; i < count; i++) {
            visit(_pdfium.FPDFFormObj_GetObject(object, i), inner, depth + 1);
          }
      }
    }

    final count = _pdfium.FPDFPage_CountObjects(page);
    for (var i = 0; i < count; i++) {
      visit(_pdfium.FPDFPage_GetObject(page, i), null, 0);
    }
    return found;
  }

  /// [places] with those that touch made one: programs cut a picture into
  /// strips, or print a line drawing over its colours.
  /// Leaves out what is too small to be more than a letter or an ornament
  /// on a page of [width] and [height].
  static List<PdfPicturePlace> joined(
    List<PdfPicturePlace> places, {
    required double width,
    required double height,
  }) {
    final out = <PdfPicturePlace>[];
    for (var place in places) {
      for (var i = 0; i < out.length; i++) {
        final other = out[i];
        final reach = Rectangle(
          place.box.left - 1,
          place.box.top - 1,
          place.box.width + 2,
          place.box.height + 2,
        );
        if (!reach.intersects(other.box)) continue;
        out.removeAt(i);
        place = PdfPicturePlace._(
          null,
          place.box.boundingBox(other.box),
          max(place.pixels, other.pixels),
          false,
          '${other._key}+${place._key}',
        );
        // It may now touch one it didn't before.
        i = -1;
      }
      out.add(place);
    }
    return [
      for (final place in out)
        if (min(place.box.width, place.box.height) >= 20 &&
            place.box.width * place.box.height >= width * height * 0.007 &&
            place.pixels * max(place.box.width, place.box.height) >= 32)
          place,
    ];
  }

  /// Leaves out of [pages] what comes again on three pages or more: an
  /// ornament, a logo or the paper the book is printed on.
  static List<List<PdfPicturePlace>> withoutOrnaments(
    List<List<PdfPicturePlace>> pages,
  ) {
    final counts = <String, int>{};
    for (final page in pages) {
      for (final key in {for (final place in page) place._key}) {
        counts.update(key, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return [
      for (final page in pages)
        [
          for (final place in page)
            if (counts[place._key]! < 3) place,
        ],
    ];
  }

  /// The picture at [place] on [page], or null when there is nothing to
  /// see.
  ({String mediaType, Uint8List bytes})? read(
    FPDF_PAGE page,
    PdfPicturePlace place,
  ) {
    if (place._image != null && place.isPlain) {
      // The page was closed since; its objects have new addresses.
      final image = _imageLike(page, place);
      final photo = image == null ? null : _photo(page, image);
      if (photo != null) return (mediaType: 'image/jpeg', bytes: photo);
    }
    final bitmap = _drawn(page, place);
    return bitmap == null || bitmap.isBlank ? null : bitmap.encode();
  }

  FPDF_PAGEOBJECT? _imageLike(FPDF_PAGE page, PdfPicturePlace place) {
    for (final other in placesOn(page)) {
      if (other._key == place._key && other.box == place.box) {
        final address = other._image;
        return address == null ? null : Pointer.fromAddress(address);
      }
    }
    return null;
  }

  /// The JPEG [image] is kept as, or null when it isn't one, or shows only
  /// together with a mask or with colours other apps get wrong.
  Uint8List? _photo(FPDF_PAGE page, FPDF_PAGEOBJECT image) {
    if (_pdfium.FPDFImageObj_GetImageFilterCount(image) != 1) return null;
    final length = _pdfium.FPDFImageObj_GetImageFilter(
      image,
      0,
      _name.cast(),
      _nameLength,
    );
    if (length < 1 || length > _nameLength) return null;
    final filter = String.fromCharCodes(_name.asTypedList(length - 1));
    if (filter != 'DCTDecode' && filter != 'DCT') return null;
    if (_pdfium.FPDFImageObj_GetImageMetadata(image, page, _metadata) == 0 ||
        _metadata.ref.bits_per_pixel > 24 ||
        !const {
          FPDF_COLORSPACE_DEVICEGRAY,
          FPDF_COLORSPACE_DEVICERGB,
          FPDF_COLORSPACE_CALGRAY,
          FPDF_COLORSPACE_CALRGB,
          FPDF_COLORSPACE_ICCBASED,
        }.contains(_metadata.ref.colorspace) ||
        _hasMask(page, image)) {
      return null;
    }
    final size = _pdfium.FPDFImageObj_GetImageDataRaw(image, nullptr, 0);
    final buffer = calloc<Uint8>(size);
    try {
      _pdfium.FPDFImageObj_GetImageDataRaw(image, buffer.cast(), size);
      final bytes = Uint8List.fromList(buffer.asTypedList(size));
      final isJpeg = size > 100 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      // A camera's note on which way is up would turn it once more.
      final start = isJpeg ? String.fromCharCodes(bytes.take(64)) : '';
      return isJpeg && !start.contains('Exif') ? bytes : null;
    } finally {
      calloc.free(buffer);
    }
  }

  bool _hasMask(FPDF_PAGE page, FPDF_PAGEOBJECT image) {
    final bitmap = _pdfium.FPDFImageObj_GetRenderedBitmap(
      _document,
      page,
      image,
    );
    if (bitmap == nullptr) return true;
    try {
      final format = _pdfium.FPDFBitmap_GetFormat(bitmap);
      if (format != FPDFBitmap_BGRA && format != FPDFBitmap_BGRA_Premul) {
        return false;
      }
      final stride = _pdfium.FPDFBitmap_GetStride(bitmap);
      final height = _pdfium.FPDFBitmap_GetHeight(bitmap);
      final width = _pdfium.FPDFBitmap_GetWidth(bitmap);
      final bytes = _pdfium.FPDFBitmap_GetBuffer(
        bitmap,
      ).cast<Uint8>().asTypedList(stride * height);
      var clear = 0;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (bytes[y * stride + x * 4 + 3] < 250) clear++;
        }
      }
      // Its edges, between two pixels of the page, are half clear.
      return clear > width * height * 0.01 + (width + height) * 2;
    } finally {
      _pdfium.FPDFBitmap_Destroy(bitmap);
    }
  }

  /// What [page] shows at [place], as sharp as the picture is.
  PdfBitmap? _drawn(FPDF_PAGE page, PdfPicturePlace place) {
    final box = place.box;
    final scale = min(
      max(place.pixels, 1.0),
      _longest / max(box.width, box.height),
    );
    final pageWidth = (_pdfium.FPDF_GetPageWidthF(page) * scale).round();
    final pageHeight = (_pdfium.FPDF_GetPageHeightF(page) * scale).round();
    Point<int> onPage(double x, double y) {
      _pdfium.FPDF_PageToDevice(
        page,
        0,
        0,
        pageWidth,
        pageHeight,
        0,
        x,
        y,
        _ints,
        _ints + 1,
      );
      return Point(_ints[0], _ints[1]);
    }

    final shown = Rectangle.fromPoints(
      onPage(box.left, box.top),
      onPage(box.right, box.bottom),
    ).intersection(Rectangle(0, 0, pageWidth, pageHeight));
    if (shown == null || shown.width < 8 || shown.height < 8) return null;

    final length = shown.width * shown.height * 4;
    final buffer = calloc<Uint8>(length);
    final bitmap = _pdfium.FPDFBitmap_CreateEx(
      shown.width,
      shown.height,
      FPDFBitmap_BGRx,
      buffer.cast(),
      shown.width * 4,
    );
    try {
      if (bitmap == nullptr) return null;
      _pdfium.FPDFBitmap_FillRect(
        bitmap,
        0,
        0,
        shown.width,
        shown.height,
        0xFFFFFFFF,
      );
      _pdfium.FPDF_RenderPageBitmap(
        bitmap,
        page,
        -shown.left,
        -shown.top,
        pageWidth,
        pageHeight,
        0,
        0,
      );
      return PdfBitmap(
        shown.width,
        shown.height,
        Uint8List.fromList(buffer.asTypedList(length)),
      );
    } finally {
      if (bitmap != nullptr) _pdfium.FPDFBitmap_Destroy(bitmap);
      calloc.free(buffer);
    }
  }

  /// A few of the bytes [image] is kept as, enough to know it again.
  int _sample(FPDF_PAGEOBJECT image) {
    final size = _pdfium.FPDFImageObj_GetImageDataRaw(image, nullptr, 0);
    if (size == 0) return 0;
    final buffer = calloc<Uint8>(size);
    try {
      _pdfium.FPDFImageObj_GetImageDataRaw(image, buffer.cast(), size);
      var hash = size;
      for (var i = 0; i < size; i += max(1, size ~/ 2000)) {
        hash = (hash * 31 + buffer[i]) & 0x3FFFFFFF;
      }
      return hash;
    } finally {
      calloc.free(buffer);
    }
  }
}

/// How a group of objects is placed on the page.
class _Matrix {
  const _Matrix(this.a, this.b, this.c, this.d, this.e, this.f);

  _Matrix.of(FS_MATRIX m) : this(m.a, m.b, m.c, m.d, m.e, m.f);

  final double a, b, c, d, e, f;

  /// This, inside a group placed by [outer].
  _Matrix then(_Matrix outer) => _Matrix(
    a * outer.a + b * outer.c,
    a * outer.b + b * outer.d,
    c * outer.a + d * outer.c,
    c * outer.b + d * outer.d,
    e * outer.a + f * outer.c + outer.e,
    e * outer.b + f * outer.d + outer.f,
  );

  Rectangle<double> boxOf(Rectangle<double> box) {
    final corners = [
      for (final x in [box.left, box.right])
        for (final y in [box.top, box.bottom])
          Point(a * x + c * y + e, b * x + d * y + f),
    ];
    final xs = corners.map((p) => p.x);
    final ys = corners.map((p) => p.y);
    return Rectangle.fromPoints(
      Point(xs.reduce(min), ys.reduce(min)),
      Point(xs.reduce(max), ys.reduce(max)),
    );
  }
}
