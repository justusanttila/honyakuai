import 'dart:convert';

import '../../../../core/text/furigana.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../services/paragraph_markers.dart';

/// The paragraphs of one chapter that a request asks for.
class RequestPart {
  RequestPart({
    required this.chapter,
    required Iterable<ChapterParagraph> paragraphs,
  }) : paragraphs = [
         for (final p in paragraphs)
           if (!p.isPicture) p,
       ],
       pictures = [
         for (final p in paragraphs)
           if (p.isPicture) p,
       ];

  final ChapterText chapter;

  /// The paragraphs to translate.
  final List<ChapterParagraph> paragraphs;

  /// Paragraphs that are only a picture: they are the same in the
  /// translation, so no model is asked for them.
  final List<ChapterParagraph> pictures;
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
