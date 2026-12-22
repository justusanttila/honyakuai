part of 'translation_engine.dart';

/// A batch's pages made ready for the model.
class PreparedBatch {
  /// The original XHTML/HTML of each page.
  final List<String> originalPages;

  /// Each page as Markdown, the text the model translates.
  final List<String> sourcePages;

  /// Pages kept as the original: image-only or empty.
  final List<bool> preserved;

  PreparedBatch._(this.originalPages, this.sourcePages, this.preserved);

  /// Splits a stored batch text into pages and converts them to Markdown.
  factory PreparedBatch.fromBatchText(String batchText) =>
      PreparedBatch.fromPages(splitBatchPages(batchText));

  factory PreparedBatch.fromPages(List<String> htmlPages) {
    final markdown = [
      for (final html in htmlPages)
        ParagraphJoins.apply(
          rawMarkdown(html),
          manual: ParagraphJoins.read(html),
        ),
    ];
    final preserved = [
      for (var i = 0; i < htmlPages.length; i++)
        HtmlProcessor.isImageOnlyContent(htmlPages[i]) ||
            markdown[i].trim().isEmpty,
    ];
    return PreparedBatch._(
      List.unmodifiable(htmlPages),
      List.unmodifiable(markdown),
      List.unmodifiable(preserved),
    );
  }

  /// Page [html] as Markdown, one line per line of the page, before
  /// broken lines are joined (see [ParagraphJoins]).
  static String rawMarkdown(String html) => MarkdownConverter.htmlToMarkdown(
    TranslationEngine._convertCornerBracketsToAngleBracketEntities(
      html.replaceAll('\r', ''),
    ),
  );

  static List<String> splitBatchPages(String batchText) =>
      batchPageSeparatorRegex.hasMatch(batchText)
      ? batchText.split(batchPageSeparatorRegex)
      : [batchText];

  bool get isMultiPage => sourcePages.length > 1;

  /// The number of each page's first paragraph, counted across the
  /// batch's translated pages as in [BatchDocument.paragraphs].
  late final List<int> firstParagraph = () {
    final firsts = <int>[];
    var next = 1;
    for (var i = 0; i < sourcePages.length; i++) {
      firsts.add(next);
      if (!preserved[i]) {
        next += BatchDocument.contentLines(sourcePages[i]).length;
      }
    }
    return List<int>.unmodifiable(firsts);
  }();

  /// The pages sent to the model, keyed `p0`, `p1`, ... by page index,
  /// with a `⟦n⟧` marker before each paragraph.
  Map<String, String> get pagesToSend => {
    for (var i = 0; i < sourcePages.length; i++)
      if (!preserved[i])
        'p$i': ParagraphMarkers.mark(sourcePages[i], firstParagraph[i]),
  };

  bool get nothingToTranslate => pagesToSend.isEmpty;

  /// The input as the model reads it.
  String get modelInput => isMultiPage
      ? jsonEncode({'pages': pagesToSend})
      : jsonEncode({'content': pagesToSend['p0'] ?? ''});

  /// All source Markdown joined, for glossary matching.
  String get sourceText => sourcePages.join(' ');
}

/// The translation of one batch after post-processing and checks.
class BatchOutput {
  final BatchDocument document;

  /// The batch as XHTML pages joined with the page separator, as export
  /// expects.
  final String translatedHtml;
  final List<GlossaryEntry> glossaryEntries;
  final List<TranslationIssue> issues;
  final String? stopReason;

  const BatchOutput({
    required this.document,
    required this.translatedHtml,
    required this.glossaryEntries,
    required this.issues,
    this.stopReason,
  });

  String get status => ReviewStatus.fromIssues(issues);
  bool get hasErrors => issues.any((i) => i.severity == IssueSeverity.error);
  int get errorCount =>
      issues.where((i) => i.severity == IssueSeverity.error).length;
}

/// Reads the translated pages out of a decoded model answer (tool
/// arguments or JSON found in text). A page the model left out is null.
List<String?> _markdownPagesFromObject(
  Map<String, dynamic> parsed, {
  required int pageCount,
}) {
  parsed = JsonDebris.repairAnswer(parsed);
  final pages = List<String?>.filled(pageCount, null);
  final pagesField = _extractPagesLikeField(parsed);
  if (pagesField != null) {
    for (var i = 0; i < pageCount; i++) {
      final value = pagesField['p$i'];
      if (value is String && value.trim().isNotEmpty) {
        pages[i] = _normalizeEscapedNewlines(value).trim();
      }
    }
    return pages;
  }
  final content = _extractContentLikeField(parsed);
  if (content is! String) {
    // Every page stays missing, which the checks report as errors.
    AppLogger().w('No "content" or "pages" field in the answer');
    return pages;
  }
  final md = _normalizeEscapedNewlines(content);
  if (pageCount > 1 && batchPageSeparatorRegex.hasMatch(md)) {
    final parts = md.split(batchPageSeparatorRegex);
    for (var i = 0; i < pageCount && i < parts.length; i++) {
      if (parts[i].trim().isNotEmpty) pages[i] = parts[i].trim();
    }
  } else if (md.trim().isNotEmpty && pageCount > 0) {
    pages[0] = md.trim();
  }
  return pages;
}

List<GlossaryEntry> _glossaryEntriesFromObject(Map<String, dynamic> parsed) {
  parsed = JsonDebris.repairAnswer(parsed);
  final entries = <GlossaryEntry>[];
  final raw = parsed['glossary_entries'];
  if (raw is! List) {
    if (raw != null && !(raw is String && raw.trim().isEmpty)) {
      AppLogger().w(
        'Ignoring invalid glossary_entries payload type: ${raw.runtimeType}',
      );
    }
    return entries;
  }
  for (final entry in raw) {
    if (entry is! Map) continue;
    final term = entry['term'] as String?;
    var preferredEn = entry['preferred_en'] as String?;
    var notes = entry['notes'] as String?;
    if (term == null || preferredEn == null) continue;
    final parenMatch = RegExp(notesExtractPattern).firstMatch(preferredEn);
    if (parenMatch != null) {
      preferredEn = parenMatch.group(1)!.trim();
      final extractedNotes = parenMatch.group(2)!.trim();
      notes = notes?.isNotEmpty == true
          ? '$notes; $extractedNotes'
          : extractedNotes;
    }
    entries.add(
      GlossaryEntry(
        term: term,
        preferredEnglish: preferredEn,
        notes: notes,
        priority: defaultGlossaryPriority,
      ),
    );
  }
  return entries;
}

/// Cleans one translated page: quotes, leaked escapes, image placeholders
/// and name capitalisation. The result is what is stored and shown;
/// [TranslationEngine.renderPage] escapes it for XHTML.
String _cleanTranslatedPage(
  String md,
  List<GlossaryEntry> glossary,
  LanguagePair languages,
) {
  var page = (TranslationEngine.keepsCjkPunctuation(languages)
          ? md
          : TranslationEngine._normalizeQuotes(md))
      .replaceAll(r'\"', '"')
      // Older answers carry escaped angle brackets; store them plain.
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
  page = HtmlProcessor.repairImagePlaceholders(page);
  if (glossary.isNotEmpty) {
    page = GlossaryMatcher.fixCapitalizationInTranslation(page, glossary);
  }
  return page;
}

/// Turns the model's pages into a [BatchOutput] and runs the checks.
BatchOutput _finishBatch(
  PreparedBatch prepared, {
  required int batchIndex,
  required List<String?> aiPages,
  required List<GlossaryEntry> glossaryEntries,
  required List<GlossaryEntry> relevantGlossary,
  String? stopReason,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
  BatchDocument? previousBatch,
}) {
  // Put each answer back paragraph by paragraph before anything else, so
  // a split or merged paragraph cannot shift the rest of the page.
  final alignment = <TranslationIssue>[];
  final translated = <String?>[];
  final sourcePages = List<String>.from(prepared.sourcePages);
  // Paragraphs the model joined to the one before them, by number.
  final joined = <int>{};
  for (var i = 0; i < prepared.sourcePages.length; i++) {
    if (prepared.preserved[i]) {
      translated.add(null);
      continue;
    }
    final answer = HtmlDebris.strip(
      JsonDebris.strip(
        i < aiPages.length ? aiPages[i] ?? '' : '',
        source: prepared.sourcePages[i],
      ),
      source: prepared.sourcePages[i],
    );
    var page = answer;
    if (answer.trim().isNotEmpty) {
      final aligned = ParagraphMarkers.align(
        source: prepared.sourcePages[i],
        answer: answer,
        page: i,
        first: prepared.firstParagraph[i],
        batchIndex: batchIndex,
      );
      page = aligned.text;
      alignment.addAll(aligned.issues);
      if (aligned.source != null) sourcePages[i] = aligned.source!;
      joined.addAll(aligned.joined);
    }
    translated.add(_cleanTranslatedPage(page, relevantGlossary, languages));
  }
  if (joined.isNotEmpty) {
    // Later paragraphs moved up by one for each join before them.
    for (var i = 0; i < alignment.length; i++) {
      alignment[i] = _renumbered(alignment[i], batchIndex, joined);
    }
  }
  final document = BatchDocument(
    batchIndex: batchIndex,
    sourcePages: sourcePages,
    translatedPages: translated,
  );
  return BatchOutput(
    document: document,
    translatedHtml: TranslationEngine.renderBatch(
      prepared.originalPages,
      translated,
    ),
    glossaryEntries: glossaryEntries,
    issues: [
      ...alignment,
      if (previousBatch != null)
        ...TranslationChecks.repeatedFrom(previousBatch, document),
      // A paragraph that came back empty keeps its Japanese and is already
      // an error; it is not reported a second time as left in Japanese.
      ...TranslationChecks.run(
        document,
        glossary: relevantGlossary,
        stopReason: stopReason,
        languages: languages,
      ).where(
        (issue) =>
            issue.code != 'leftover_japanese' ||
            !alignment.any(
              (a) => a.code == 'paragraph_missing' && a.alias == issue.alias,
            ),
      ),
    ],
    stopReason: stopReason,
  );
}

/// [issue] with its paragraph numbered as after the [joined] paragraphs
/// were made part of the one before them.
TranslationIssue _renumbered(
  TranslationIssue issue,
  int batchIndex,
  Set<int> joined,
) {
  final parsed = issue.alias == null
      ? null
      : BatchDocument.parseAlias(issue.alias!);
  if (parsed == null || parsed.$1 != batchIndex) return issue;
  final shift = joined.where((n) => n <= parsed.$2).length;
  if (shift == 0) return issue;
  return TranslationIssue(
    code: issue.code,
    severity: issue.severity,
    origin: issue.origin,
    message: issue.message,
    alias: BatchDocument.aliasFor(batchIndex, parsed.$2 - shift),
    quote: issue.quote,
    suggestion: issue.suggestion,
  );
}
