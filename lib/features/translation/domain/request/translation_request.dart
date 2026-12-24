import 'dart:convert';

import '../../../../core/language/language_profile.dart';
import '../../../../core/text/furigana.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../summaries/domain/summary_text.dart';
import '../../data/repositories/translation_repository.dart';
import '../services/paragraph_markers.dart';

/// The paragraphs of one chapter that a request asks for.
class RequestPart {
  RequestPart({
    required this.chapter,
    required Iterable<ChapterParagraph> paragraphs,
    this.hasSummary = false,
  }) : paragraphs = [
         for (final p in paragraphs)
           if (!p.isPicture) p,
       ],
       pictures = [
         for (final p in paragraphs)
           if (p.isPicture) p,
       ];

  final ChapterText chapter;

  /// Whether the chapter has summary lines already.
  final bool hasSummary;

  /// The paragraphs to translate.
  final List<ChapterParagraph> paragraphs;

  /// Paragraphs that are only a picture: they are the same in the
  /// translation, so no model is asked for them.
  final List<ChapterParagraph> pictures;

  /// How many summary lines to ask for: about one for each thousand tokens
  /// of translation, and at least one. A few paragraphs missing from a
  /// chapter that has a summary need none.
  int summaryLines(LanguagePair languages) {
    if (paragraphs.isEmpty) return 0;
    final tokens = SummaryText.tokensOf(paragraphs, languages);
    if (hasSummary && tokens < _summaryTokens && !_isWholeChapter) return 0;
    return SummaryText.linesFor(tokens);
  }

  static const _summaryTokens = 400;

  bool get _isWholeChapter {
    final asked = {for (final p in paragraphs) p.id};
    return chapter.paragraphs.every((p) => p.isPicture || asked.contains(p.id));
  }
}

/// A paragraph with its number in a request.
class AskedParagraph {
  const AskedParagraph(this.number, this.page, this.paragraph, this.follows);

  final int number;

  /// Which of the request's parts it is in.
  final int page;
  final ChapterParagraph paragraph;

  /// Whether it comes right after the paragraph numbered before it.
  final bool follows;
}

/// What one request asks the model to translate: a stretch of a chapter,
/// or a few short chapters, each on a page of its own (`p0`, `p1`, ...).
/// Paragraphs are numbered from 1 through the whole request.
class TranslationRequest {
  TranslationRequest(List<RequestPart> parts)
    : parts = List.unmodifiable(parts) {
    var number = 0;
    for (final (page, part) in parts.indexed) {
      ChapterParagraph? before;
      for (final p in part.paragraphs) {
        number++;
        asked[number] = AskedParagraph(
          number,
          page,
          p,
          before != null && before.lastNumber + 1 == p.number,
        );
        before = p;
      }
    }
  }

  final List<RequestPart> parts;

  /// The paragraphs to translate by number, in order.
  final Map<int, AskedParagraph> asked = {};

  bool get nothingToTranslate => asked.isEmpty;

  Iterable<ChapterParagraph> get paragraphs =>
      asked.values.map((a) => a.paragraph);

  /// The chapters whose last line is asked for here with nothing before it
  /// left to translate, so the model knows how they end, and which have a
  /// title to judge by that. Doing a few passages of a translated chapter
  /// over finishes nothing.
  List<ChapterText> get finishedChapters => [
    for (final part in parts)
      if (_finishes(part)) part.chapter,
  ];

  /// The chapters whose title has no translation yet, which is asked for
  /// with their text.
  List<ChapterText> get untitledChapters => [
    for (final part in parts)
      if (part.paragraphs.isNotEmpty &&
          part.chapter.translatedTitle.trim().isEmpty &&
          TranslationRepository.isTitleToTranslate(part.chapter.title))
        part.chapter,
  ];

  static bool _finishes(RequestPart part) {
    final chapter = part.chapter;
    if (chapter.title.trim().isEmpty ||
        chapter.translatedTitle.trim().isEmpty) {
      return false;
    }
    final asked = {for (final p in part.paragraphs) p.id};
    final text = chapter.paragraphs.where((p) => !p.isPicture).toList();
    return text.isNotEmpty &&
        asked.contains(text.last.id) &&
        text.every((p) => p.isTranslated || asked.contains(p.id)) &&
        (!text.every((p) => p.isTranslated) ||
            text.every((p) => asked.contains(p.id)));
  }

  /// Asks for the titles of the [untitledChapters] and for a better one for
  /// the [finishedChapters], or null when there is neither.
  String? get titleQuestion {
    final questions = [?_missingTitleQuestion, ?_betterTitleQuestion];
    return questions.isEmpty ? null : questions.join('\n');
  }

  String? get _missingTitleQuestion {
    final chapters = untitledChapters;
    if (chapters.isEmpty) return null;
    final titles = [
      for (final c in chapters)
        '"${c.number}": ${Furigana.forModel(c.title, {}).trim()}',
    ].join(' | ');
    return 'Chapter titles not translated yet: $titles. Translate them too, '
        'in titles under the chapter\'s number. Keep the chapter number when '
        'the title has one.';
  }

  String? get _betterTitleQuestion {
    final chapters = finishedChapters;
    if (chapters.isEmpty) return null;
    final titles = [
      for (final c in chapters)
        '"${c.number}": ${c.translatedTitle.trim()} (${c.title.trim()})',
    ].join(' | ');
    return 'Chapters that end in this text, with their titles: $titles. '
        'If a title turns out to miss the point now that you know the whole '
        'chapter, give a better one in better_titles under the chapter\'s '
        'number. Most titles are fine: leave those out.';
  }

  /// Asks for summary lines, or null when none are wanted. Chapters in
  /// [except] (by row id) have theirs.
  String? summaryQuestion(
    LanguagePair languages, {
    Set<int> except = const {},
  }) {
    final wanted = [
      for (final part in parts)
        if (!except.contains(part.chapter.chapterId))
          if (part.summaryLines(languages) case final count when count > 0)
            'chapter ${part.chapter.number}: $count',
    ];
    return wanted.isEmpty
        ? null
        : 'Summary lines wanted (summaries): ${wanted.join(', ')}.';
  }

  /// Where in the book it starts.
  ({int chapterIndex, int number}) get place {
    final part = parts.first;
    final first = [...part.paragraphs, ...part.pictures]
      ..sort((a, b) => a.number.compareTo(b.number));
    return (
      chapterIndex: part.chapter.chapterIndex,
      number: first.isEmpty ? 1 : first.first.number,
    );
  }

  /// The pages as the model gets them, with a `⟦n⟧` marker before each
  /// paragraph: those of [only], or all.
  Map<String, String> pages([Set<int>? only]) {
    final result = <String, String>{};
    for (final (page, _) in parts.indexed) {
      final wanted = [
        for (final a in asked.values)
          if (a.page == page && (only == null || only.contains(a.number))) a,
      ];
      if (wanted.isEmpty) continue;
      final seen = <String>{};
      final out = StringBuffer();
      for (final a in wanted) {
        if (out.isNotEmpty) out.write(a.paragraph.gapBefore ? '\n\n\n' : '\n');
        out.write(
          '${ParagraphMarkers.marker(a.number)} '
          '${Furigana.forModel(a.paragraph.annotatedSource, seen).trim()}',
        );
      }
      result['p$page'] = out.toString();
    }
    return result;
  }

  /// [pages] as the message holds them.
  String pagesJson([Set<int>? only]) => jsonEncode({'pages': pages(only)});

  /// All of the source, for matching the glossary.
  String get sourceText => paragraphs.map((p) => p.source).join(' ');

  /// The already translated text around the paragraphs [only] (or all it
  /// asks for), for a request that fills holes in a chapter: up to [reach]
  /// paragraphs before and after each stretch. [translationOf] gives the
  /// text there is now. With [holesOnly], a stretch with nothing translated
  /// after it is left out: what comes before it is given another way.
  String? surroundings({
    Set<int>? only,
    String? Function(ChapterParagraph)? translationOf,
    bool holesOnly = true,
    int reach = 3,
  }) {
    final textOf = translationOf ?? (p) => p.translation;
    final blocks = <String>[];
    for (final (page, part) in parts.indexed) {
      final open = {
        for (final a in asked.values)
          if (a.page == page && (only == null || only.contains(a.number)))
            a.paragraph.id,
      };
      final all = part.chapter.paragraphs;
      final shown = <int>{};
      for (var i = 0; i < all.length; i++) {
        if (!open.contains(all[i].id)) continue;
        final start = i;
        while (i + 1 < all.length && open.contains(all[i + 1].id)) {
          i++;
        }
        final after = [
          for (var k = i + 1; k < all.length && k <= i + reach; k++)
            if (!open.contains(all[k].id) && textOf(all[k]) != null) k,
        ];
        if (holesOnly && after.isEmpty) continue;
        shown
          ..addAll([
            for (var k = start - reach; k < start; k++)
              if (k >= 0 && !open.contains(all[k].id) && textOf(all[k]) != null)
                k,
          ])
          ..addAll(after);
      }
      for (final k in shown.toList()..sort()) {
        if (all[k].isPicture) continue;
        blocks.add('JA: ${all[k].source}\nEN: ${textOf(all[k])}');
      }
    }
    return blocks.isEmpty ? null : blocks.join('\n');
  }
}
