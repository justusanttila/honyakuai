import 'dart:convert';

/// Issue code of a passage flagged while reading, to be translated again.
const readerFlagCode = 'reader_flag';

/// Issue code of a hidden marker that keeps a check issue the user chose
/// to ignore from coming back when the checks run again.
const ignoredCheckCode = 'ignored_check';

/// Issue code of translations that stand one paragraph off from here on.
const misalignedCode = 'misaligned';

/// How bad a problem is. An error means the text cannot be used as it is;
/// a warning is something a person should look at.
enum IssueSeverity { error, warning, info }

/// Where an issue came from. Check issues are recomputed from the text;
/// review and note issues are kept until someone dismisses them.
enum IssueOrigin { check, review, note }

/// One problem in a translated chapter.
class TranslationIssue {
  /// Machine-readable kind, such as `leftover_japanese` or `missing_page`.
  final String code;
  final IssueSeverity severity;
  final IssueOrigin origin;
  final String message;

  /// The paragraph it concerns (`c12.3`), when it concerns one.
  final String? alias;

  /// The words it is about, when it is about some words.
  final String? quote;

  /// A suggested replacement for [quote], from the AI review.
  final String? suggestion;

  const TranslationIssue({
    required this.code,
    required this.severity,
    required this.message,
    this.origin = IssueOrigin.check,
    this.alias,
    this.quote,
    this.suggestion,
  });

  Map<String, dynamic> toJson() => {
    'code': code,
    'severity': severity.name,
    'origin': origin.name,
    'message': message,
    if (alias != null) 'alias': alias,
    if (quote != null) 'quote': quote,
    if (suggestion != null) 'suggestion': suggestion,
  };

  factory TranslationIssue.fromJson(Map<String, dynamic> json) {
    T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);
    return TranslationIssue(
      code: json['code'] as String? ?? 'unknown',
      severity: byName(
        IssueSeverity.values,
        json['severity'],
        IssueSeverity.warning,
      ),
      origin: byName(IssueOrigin.values, json['origin'], IssueOrigin.check),
      message: json['message'] as String? ?? '',
      alias: json['alias'] as String?,
      quote: json['quote'] as String?,
      suggestion: json['suggestion'] as String?,
    );
  }

  static List<TranslationIssue> decodeList(String json) {
    if (json.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            TranslationIssue.fromJson(Map<String, dynamic>.from(item)),
      ];
    } on FormatException {
      return const [];
    }
  }

  static String encodeList(List<TranslationIssue> issues) =>
      jsonEncode([for (final issue in issues) issue.toJson()]);

  /// A hidden marker saying the check issue [issue] should not be shown
  /// again for this paragraph and these words.
  factory TranslationIssue.ignoring(TranslationIssue issue) => TranslationIssue(
    code: ignoredCheckCode,
    severity: IssueSeverity.info,
    origin: IssueOrigin.note,
    message: issue.code,
    alias: issue.alias,
    quote: issue.quote,
  );

  /// The same issue on another paragraph.
  TranslationIssue at(String alias) => TranslationIssue(
    code: code,
    severity: severity,
    origin: origin,
    message: message,
    alias: alias,
    quote: quote,
    suggestion: suggestion,
  );

  bool get isIgnoreMarker => code == ignoredCheckCode;

  /// What an ignore marker and the check issue it hides have in common.
  String get ignoreKey =>
      '${isIgnoreMarker ? message : code}|${alias ?? ''}|${quote ?? ''}';

  /// Issues people see: everything but ignore markers.
  static List<TranslationIssue> visible(Iterable<TranslationIssue> issues) => [
    for (final issue in issues)
      if (!issue.isIgnoreMarker) issue,
  ];

  /// The text shown to a model for this issue.
  String describe() {
    final where = alias == null ? '' : '[$alias] ';
    final words = quote == null ? '' : ' ("$quote")';
    return '$where${severity.name}: $message$words';
  }
}

/// How a chapter stands, from the issues found in it.
abstract final class ReviewStatus {
  static const pending = 'pending';
  static const clean = 'clean';
  static const needsReview = 'needs_review';
  static const failed = 'failed';

  static String fromIssues(Iterable<TranslationIssue> issues) {
    if (issues.any((i) => i.severity == IssueSeverity.error)) return failed;
    if (issues.any((i) => i.severity == IssueSeverity.warning)) {
      return needsReview;
    }
    return clean;
  }
}
