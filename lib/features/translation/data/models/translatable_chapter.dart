/// Model representing a chapter that can be translated
class TranslatableChapter {
  final String id;
  final String title;
  final String htmlContent;
  final String htmlPrefix;
  final String htmlSuffix;
  final List<String> imageRefs;
  final String? originalFilename;
  final String pageType;
  final String sourceHref;

  /// The chapter's page on a web novel site, when it came from one.
  final String? sourceUrl;

  /// Its number on that site.
  final int? siteNumber;

  const TranslatableChapter({
    required this.id,
    required this.title,
    required this.htmlContent,
    this.htmlPrefix = '',
    this.htmlSuffix = '',
    this.imageRefs = const [],
    this.originalFilename,
    required this.pageType,
    required this.sourceHref,
    this.sourceUrl,
    this.siteNumber,
  });

  TranslatableChapter copyWith({
    String? id,
    String? title,
    String? htmlContent,
    String? htmlPrefix,
    String? htmlSuffix,
    List<String>? imageRefs,
    String? originalFilename,
    String? pageType,
    String? sourceHref,
    String? sourceUrl,
    int? siteNumber,
  }) {
    return TranslatableChapter(
      id: id ?? this.id,
      title: title ?? this.title,
      htmlContent: htmlContent ?? this.htmlContent,
      htmlPrefix: htmlPrefix ?? this.htmlPrefix,
      htmlSuffix: htmlSuffix ?? this.htmlSuffix,
      imageRefs: imageRefs ?? this.imageRefs,
      originalFilename: originalFilename ?? this.originalFilename,
      pageType: pageType ?? this.pageType,
      sourceHref: sourceHref ?? this.sourceHref,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      siteNumber: siteNumber ?? this.siteNumber,
    );
  }
}
