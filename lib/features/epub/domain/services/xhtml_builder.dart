import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/services.dart' as services;

part 'xhtml_builder_documents_part.dart';
part 'xhtml_builder_helpers_part.dart';

/// Builds XHTML content for EPUB files
class XhtmlBuilder {
  static String buildCoverXhtml(
    String title,
    String cssHref,
    String? coverImageHref,
  ) {
    return buildCoverXhtmlImpl(title, cssHref, coverImageHref);
  }

  static String wrapChapterXhtml(
    String bookTitle,
    String chapterTitle,
    String cssHref,
    String htmlBody,
    {String? tocHref}
  ) {
    return wrapChapterXhtmlImpl(
      bookTitle,
      chapterTitle,
      cssHref,
      htmlBody,
      tocHref: tocHref,
    );
  }

  static String buildTitlePageXhtml(
    String title,
    String subtitle,
    String cssHref,
    String tocHref,
  ) {
    return buildTitlePageXhtmlImpl(title, subtitle, cssHref, tocHref);
  }

  static String buildTocPageXhtml(
    String title,
    List<NavItem> chapters,
    String cssHref,
  ) {
    return buildTocPageXhtmlImpl(title, chapters, cssHref);
  }

  static String buildNavXhtml(String title, List<NavItem> chapters) {
    return buildNavXhtmlImpl(title, chapters);
  }

  static String buildNcx(
    String title,
    String author,
    List<NavItem> chapters,
    String uuid,
  ) {
    return buildNcxImpl(title, author, chapters, uuid);
  }

  static String normalizeCss(String html, String cssHref) {
    return normalizeCssImpl(html, cssHref);
  }

  static String relativeCssHref(String currentHref, String targetCssHref) {
    return relativeCssHrefImpl(currentHref, targetCssHref);
  }

  static String? findSourceCoverHref(EpubBook sourceBook) {
    return findSourceCoverHrefImpl(sourceBook);
  }

  static String? extractCoverImageHref(EpubBook sourceBook, String coverHref) {
    return extractCoverImageHrefImpl(sourceBook, coverHref);
  }

  static String stripHtml(String html) {
    return stripHtmlImpl(html);
  }

  static String guessMediaType(String href) {
    return guessMediaTypeImpl(href);
  }

  static String escape(String s) {
    return escapeImpl(s);
  }

  static Future<String> getDefaultCss() async {
    return getDefaultCssImpl();
  }
}

/// Navigation item for TOC
class NavItem {
  final String title;
  final String href;

  const NavItem({required this.title, required this.href});
}
