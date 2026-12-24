part of 'translation_engine.dart';

/// The translation of a request after its answers were checked.
class RequestOutput {
  RequestOutput({
    required this.request,
    required List<ChapterParagraph> translated,
    required this.untranslated,
    required this.issues,
    this.glossaryEntries = const [],
    this.titles = const {},
    this.betterTitles = const {},
    this.summaries = const {},
    this.failure,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
  }) : translated = List.unmodifiable(translated);

  final TranslationRequest request;

  /// The paragraphs with their new translation, those the model joined as
  /// one.
  final List<ChapterParagraph> translated;

  /// The paragraphs that still have none.
  final List<ChapterParagraph> untranslated;

  /// Notes for the paragraphs above, by alias.
  final List<TranslationIssue> issues;
  final List<GlossaryEntry> glossaryEntries;

  /// The titles of the chapters asked for one, by row id.
  final Map<int, String> titles;

  /// Titles the model finds better for chapters it finished, by row id.
  final Map<int, String> betterTitles;

  /// What happens in each chapter asked for, by the chapter's row id: lines
  /// by the paragraph row they are about.
  final Map<int, Map<int, String>> summaries;

  /// Why nothing usable came back, when nothing did.
  final String? failure;

  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;

  bool get isComplete => untranslated.isEmpty;
}

/// What one answer brought.
class AnswerReport {
  const AnswerReport({required this.accepted, required this.problems});

  /// The paragraphs, by number, this answer translated.
  final Set<int> accepted;

  /// What was wrong with the rest, a line each, for the model.
  final List<String> problems;
}

class _Accepted {
  _Accepted(this.text, this.joined, {this.weak = false});

  final String text;

  /// The numbers of the paragraphs it also translates.
  final List<int> joined;

  /// Whether to ask for it again while there are tries left: it is used
  /// when nothing better comes.
  final bool weak;
}

/// Collects a request's translation over one or more answers: a paragraph
/// that came back well is kept, and only the others are asked for again.
class RequestProgress {
  RequestProgress(
    this.request, {
    this.glossary = const [],
    this.languages = LanguagePair.japaneseToEnglish,
    this.earlier = const [],
  });

  final TranslationRequest request;

  /// The glossary entries that matter for the request.
  final List<GlossaryEntry> glossary;
  final LanguagePair languages;

  /// The translated text right before the request, which the model has in
  /// front of it and may copy.
  final List<ChapterParagraph> earlier;

  final _accepted = <int, _Accepted>{};
  final _glossaryEntries = <GlossaryEntry>[];
  final _notes = <TranslationIssue>[];
  final _titles = <int, String>{};
  final _betterTitles = <int, String>{};
  final _summaries = <int, Map<int, String>>{};

  /// Why the last answer's version of a paragraph was not used.
  final _why = <int, String>{};
  String? _failure;

  /// Whether any paragraph has a translation to use.
  bool get hasAny => _accepted.isNotEmpty;

  /// The chapters, by row id, whose summary lines are here.
  Set<int> get summarized => _summaries.keys.toSet();

  /// The paragraphs to ask for: those with no translation, or a poor one.
  Set<int> get open {
    final done = {
      for (final MapEntry(key: number, value: answer) in _accepted.entries)
        if (!answer.weak) ...[number, ...answer.joined],
    };
    return {
      for (final number in request.asked.keys)
        if (!done.contains(number)) number,
    };
  }

  /// The text there is now for a paragraph of the chapters asked for.
  String? textOf(ChapterParagraph paragraph) {
    for (final MapEntry(key: number, value: asked) in request.asked.entries) {
      if (asked.paragraph.id == paragraph.id) return _accepted[number]?.text;
    }
    return paragraph.translation;
  }

  /// Notes that an attempt gave no usable answer at all, for [reason].
  void fail(String reason) => _failure = reason;

  /// Takes the paragraphs [asked] for from [answer], the arguments of the
  /// submit tool or the JSON of a text answer.
  AnswerReport add(
    Map<String, dynamic> answer, {
    required Set<int> asked,
    String? stopReason,
  }) {
    final pages = _pagesFromAnswer(answer, request.parts.length);
    final problems = <String>[];
    final given = <int, ChapterParagraph>{};
    final joined = <int, List<int>>{};
    final sources = request.pages(asked);
    if (sources.length == 1 && pages.length == 1) {
      // Asked for one page, a model may call it p0 whatever its name.
      final page = pages.values.single;
      pages
        ..clear()
        ..[int.parse(sources.keys.single.substring(1))] = page;
    }
    for (var page = 0; page < request.parts.length; page++) {
      final source = sources['p$page'];
      if (source == null) continue;
      final text = HtmlDebris.strip(
        JsonDebris.strip(pages[page] ?? '', source: source),
        source: source,
      );
      if (text.trim().isEmpty) {
        problems.add('Page p$page has no translation.');
        continue;
      }
      final onPage = request.asked.values.where((a) => a.page == page);
      final aligned = ParagraphMarkers.align(
        answer: text,
        asked: [
          for (final a in onPage)
            if (asked.contains(a.number)) a.number,
        ],
        known: {for (final a in onPage) a.number},
        follows: {
          for (final a in onPage)
            if (a.follows) a.number,
        },
      );
      if (aligned.refused case final refused?) {
        problems.add('Page p$page $refused.');
        continue;
      }
      joined.addAll(aligned.joined);
      for (final MapEntry(key: number, value: raw) in aligned.texts.entries) {
        final clean = _cleanTranslation(raw, glossary, languages);
        if (clean.isEmpty) continue;
        given[number] = ChapterParagraph(
          chapterIndex: request.asked[number]!.paragraph.chapterIndex,
          rows: [
            for (final n in [number, ...?aligned.joined[number]])
              ...request.asked[n]!.paragraph.rows,
          ],
          translation: clean,
        );
      }
      if (aligned.extra case final extra?) {
        final first = onPage.first.paragraph;
        _notes.add(
          TranslationIssue(
            code: 'extra_text',
            severity: IssueSeverity.warning,
            alias: first.alias,
            quote: extra.length > 80 ? '${extra.substring(0, 80)}…' : extra,
            message:
                'The answer had text before this paragraph that belongs to '
                'no paragraph, so it was left out.',
          ),
        );
      }
    }

    final rejected = <int, String>{};
    final weak = <int, String>{};
    final byAlias = {
      for (final MapEntry(key: number, value: p) in given.entries)
        p.alias: number,
    };
    final paragraphs = given.values.toList();
    for (final issue in [
      ...TranslationChecks.run(paragraphs, languages: languages),
      ...TranslationChecks.repeatedFrom(earlier, paragraphs),
    ]) {
      final number = byAlias[issue.alias];
      if (number == null || issue.severity != IssueSeverity.error) continue;
      switch (issue.code) {
        case 'image_placeholder':
          final lost = TranslationChecks.lostImages(
            given[number]!.source,
            given[number]!.translation!,
          );
          weak[number] = 'lost ${lost.join(', ')}';
        case 'too_short':
          for (final MapEntry(key: n, value: p) in given.entries) {
            if (p.chapterIndex != given[number]!.chapterIndex) continue;
            final ratio = TranslationChecks.lengthRatio(
              [p],
              languages,
              minSource: 20,
            );
            if (ratio != null &&
                ratio < TranslationChecks.minLengthRatioError) {
              weak[n] =
                  'is far shorter than its source, so text seems to be missing';
            }
          }
        case 'leftover_japanese':
          rejected[number] = 'was left in ${languages.source.name}';
        case 'repeated_text':
          rejected[number] =
              'repeats the translation of an earlier paragraph, but its '
              'source says something else';
      }
    }
    // The text ended at a quotation mark there, so the last paragraph that
    // came is cut short: it is used only when nothing better comes.
    for (final page in _brokenPages(answer)) {
      final numbers = [
        for (final number in given.keys)
          if (request.asked[number]!.page == page) number,
      ];
      if (numbers.isEmpty) continue;
      weak[numbers.reduce((a, b) => a > b ? a : b)] =
          'was cut off at a quotation mark';
    }
    if (stopReason != null &&
        TranslationChecks.truncationStopReasons.contains(stopReason)) {
      problems.add('The reply stopped at the output token limit.');
      if (given.isNotEmpty) {
        final last = given.keys.reduce((a, b) => a > b ? a : b);
        rejected[last] = 'was cut off';
      }
    }

    final accepted = <int>{};
    for (final MapEntry(key: number, value: p) in given.entries) {
      final others = joined[number] ?? const <int>[];
      if (rejected[number] case final why?) {
        for (final n in [number, ...others]) {
          _why[n] = why;
        }
        problems.add('${ParagraphMarkers.marker(number)} $why.');
        continue;
      }
      final numbers = {number, ...others};
      _accepted.removeWhere(
        (n, answer) => {n, ...answer.joined}.any(numbers.contains),
      );
      _accepted[number] = _Accepted(
        p.translation!,
        others,
        weak: weak.containsKey(number),
      );
      accepted.addAll(numbers);
      if (weak[number] case final why?) {
        problems.add('${ParagraphMarkers.marker(number)} $why.');
      }
    }
    final covered = {
      for (final number in given.keys) ...[number, ...?joined[number]],
    };
    final missing = [
      for (final number in asked)
        if (!covered.contains(number)) number,
    ];
    for (final number in missing) {
      _why.remove(number);
    }
    if (missing.isNotEmpty && missing.length < asked.length) {
      problems.add(
        'No translation came back for '
        '${missing.map(ParagraphMarkers.marker).join(' ')}.',
      );
    }
    if (accepted.isEmpty) {
      _failure = problems.isEmpty
          ? 'The answer held no translation.'
          : problems.join(' ');
    } else {
      // The terms of an answer that was thrown away may be as wrong as it.
      _glossaryEntries.addAll(_glossaryEntriesFromObject(answer));
      _titles.addAll(_titlesFromObject(answer, request, languages));
      _betterTitles.addAll(_betterTitlesFromObject(answer, request));
      // The first ones stay: an answer to only what was still open knows
      // less of what happens.
      for (final MapEntry(:key, :value) in _summariesFromObject(
        answer,
        request,
        languages,
      ).entries) {
        _summaries.putIfAbsent(key, () => value);
      }
    }
    return AnswerReport(accepted: accepted, problems: problems);
  }

  /// The result with what there is now.
  RequestOutput finish({
    int inputTokens = 0,
    int outputTokens = 0,
    int cacheReadTokens = 0,
  }) {
    final notes = <TranslationIssue>[];
    final translated = <ChapterParagraph>[];
    final numbers = _accepted.keys.toList()..sort();
    final done = <int>{};
    for (final number in numbers) {
      final answer = _accepted[number]!;
      done
        ..add(number)
        ..addAll(answer.joined);
      var paragraph = ChapterParagraph(
        chapterIndex: request.asked[number]!.paragraph.chapterIndex,
        rows: [
          for (final n in [number, ...answer.joined])
            ...request.asked[n]!.paragraph.rows,
        ],
        translation: answer.text,
      );
      final lost = TranslationChecks.lostImages(paragraph.source, answer.text);
      if (lost.isNotEmpty) {
        // A picture must not vanish from the book because the model forgot
        // it: it goes to the end of the paragraph.
        paragraph = paragraph.withTranslation(
          '${answer.text} ${lost.join(' ')}',
        );
        notes.add(
          TranslationIssue(
            code: 'image_moved',
            severity: IssueSeverity.warning,
            alias: paragraph.alias,
            message:
                'The model left out a picture here, so it was put at the end '
                'of the paragraph.',
          ),
        );
      }
      translated.add(paragraph);
    }
    final untranslated = <ChapterParagraph>[];
    for (final MapEntry(key: number, value: asked) in request.asked.entries) {
      if (done.contains(number)) continue;
      untranslated.add(asked.paragraph);
      if (translated.isEmpty) continue;
      final why = _why[number];
      notes.add(
        TranslationIssue(
          code: 'paragraph_missing',
          severity: IssueSeverity.error,
          alias: asked.paragraph.alias,
          message: why == null
              ? 'No translation came back for this paragraph.'
              : 'Not translated: the answer $why.',
        ),
      );
    }
    if (translated.isEmpty && untranslated.isNotEmpty) {
      notes.add(
        TranslationIssue(
          code: 'no_answer',
          severity: IssueSeverity.error,
          alias: untranslated.first.alias,
          message:
              'No usable translation came back: '
              '${_failure ?? 'the answer was empty.'}',
        ),
      );
    }
    return RequestOutput(
      request: request,
      translated: translated,
      untranslated: untranslated,
      issues: [
        ...notes,
        ..._notes,
        ...TranslationChecks.repeatedFrom(earlier, translated),
        ...TranslationChecks.run(
          translated,
          glossary: glossary,
          languages: languages,
        ),
      ],
      glossaryEntries: _glossaryEntries,
      titles: _titles,
      betterTitles: untranslated.isEmpty ? _betterTitles : const {},
      summaries: _summaries,
      failure: translated.isEmpty && untranslated.isNotEmpty
          ? _failure ?? 'The answer was empty.'
          : null,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      cacheReadTokens: cacheReadTokens,
    );
  }
}

/// Reads the translated pages out of a decoded model answer (tool
/// arguments or JSON found in text), by page number. A page the model left
/// out is not there.
Map<int, String> _pagesFromAnswer(Map<String, dynamic> parsed, int pageCount) {
  parsed = JsonDebris.repairAnswer(parsed);
  final pages = <int, String>{};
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
    // Every page stays missing, so all of it is asked for again.
    AppLogger().w('No "pages" field in the answer');
    return pages;
  }
  final text = _normalizeEscapedNewlines(content).trim();
  if (text.isNotEmpty) pages[0] = text;
  return pages;
}

/// The pages whose string a decoder ended at a quotation mark inside the
/// text: the rest of it follows them as keys that are no page.
Set<int> _brokenPages(Map<String, dynamic> answer) {
  const fields = {'glossary_entries', 'summaries', 'titles', 'better_titles'};
  final broken = <int>{};
  int? page;
  for (final key in (_extractPagesLikeField(answer) ?? const {}).keys) {
    if (RegExp(r'^p\d+$').hasMatch(key)) {
      page = int.parse(key.substring(1));
    } else if (page != null && !fields.contains(key)) {
      broken.add(page);
    }
  }
  return broken;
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
  String? textOf(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;
  for (final entry in raw) {
    if (entry is! Map) continue;
    final term = entry['term'];
    final rendering = entry['preferred_en'];
    if (term is! String || rendering is! String) continue;
    var preferredEn = rendering;
    var notes = textOf(entry['notes']);
    final parenMatch = RegExp(notesExtractPattern).firstMatch(preferredEn);
    if (parenMatch != null) {
      preferredEn = parenMatch.group(1)!.trim();
      final extractedNotes = parenMatch.group(2)!.trim();
      notes = notes == null ? extractedNotes : '$notes; $extractedNotes';
    }
    entries.add(
      GlossaryEntry(
        term: Furigana.strip(term),
        preferredEnglish: preferredEn,
        reading: textOf(entry['reading']),
        gender: GlossaryEntry.genderOf(entry['gender']),
        notes: notes,
        priority: defaultGlossaryPriority,
      ),
    );
  }
  return entries;
}

/// Cleans one translated paragraph: quotes, leaked escapes, image
/// placeholders and name capitalisation. The result is what is stored and
/// shown; [TranslationEngine.renderPage] escapes it for XHTML.
String _cleanTranslation(
  String text,
  List<GlossaryEntry> glossary,
  LanguagePair languages,
) {
  var clean =
      (TranslationEngine.keepsCjkPunctuation(languages)
              ? text
              : TranslationEngine._normalizeQuotes(text))
          .replaceAll(r'\"', '"')
          // Older models answer with escaped angle brackets; store them
          // plain.
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>');
  clean = HtmlProcessor.repairImagePlaceholders(clean);
  if (glossary.isNotEmpty) {
    clean = GlossaryMatcher.fixCapitalizationInTranslation(clean, glossary);
  }
  // A reading the model copied would show with its braces.
  return Furigana.strip(clean).trim();
}

/// One title out of an answer, or null when it is none.
String? _titleFrom(Object? value) {
  if (value is! String) return null;
  final title = Furigana.strip(value.replaceAll(RegExp(r'\s+'), ' ')).trim();
  return title.isEmpty || title.length > 200 ? null : title;
}

/// The titles in [answer] for the chapters [request] asks one for, by row
/// id. One left in the original language is no translation.
Map<int, String> _titlesFromObject(
  Map<String, dynamic> answer,
  TranslationRequest request,
  LanguagePair languages,
) {
  final raw = answer['titles'];
  if (raw is! Map) return const {};
  final result = <int, String>{};
  for (final chapter in request.untitledChapters) {
    final title = _titleFrom(raw['${chapter.number}']);
    if (title == null) continue;
    if (LanguageText.leftoverSpans(languages, title).isNotEmpty) continue;
    result[chapter.chapterId] = title;
  }
  return result;
}

/// The better titles in [answer] for the chapters [request] finishes, by
/// row id. One that only differs in case or marks is no suggestion.
Map<int, String> _betterTitlesFromObject(
  Map<String, dynamic> answer,
  TranslationRequest request,
) {
  final raw = answer['better_titles'];
  if (raw is! Map) return const {};
  String bare(String title) => title.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    ' ',
  );
  final result = <int, String>{};
  for (final chapter in request.finishedChapters) {
    final title = _titleFrom(raw['${chapter.number}']);
    if (title == null) continue;
    if (bare(title).trim() == bare(chapter.translatedTitle).trim()) continue;
    result[chapter.chapterId] = title;
  }
  return result;
}

/// The summary lines in [answer] for the chapters of [request] that want
/// some, by row id.
Map<int, Map<int, String>> _summariesFromObject(
  Map<String, dynamic> answer,
  TranslationRequest request,
  LanguagePair languages,
) {
  final raw = answer['summaries'];
  final result = <int, Map<int, String>>{};
  for (final (page, part) in request.parts.indexed) {
    final wanted = part.summaryLines(languages);
    if (wanted == 0) continue;
    final lines = SummaryText.parse(
      SummaryText.linesOf(raw, part.chapter.number),
      rows: {
        for (final MapEntry(key: number, value: asked) in request.asked.entries)
          if (asked.page == page) number: asked.paragraph.id,
      },
      wanted: wanted,
    );
    if (lines.isNotEmpty) result[part.chapter.chapterId] = lines;
  }
  return result;
}
