import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../review/domain/batch_document.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'syosetu_html_parser.dart';

/// Puts the breaks between scenes back into web novels imported before
/// they were kept.
///
/// The import used to treat any run of blank lines as one paragraph
/// boundary, so a break the author made with two or more blank lines was
/// lost. The novel's combined file still has them: it is parsed again,
/// and each stored page gets [SyosetuHtmlParser.sceneGapHtml] before the
/// line that follows a break. Lines are found by their line id on the site
/// (`L12`, `p12`) and the start of their text. Translated batches also get
/// the break in their stored source Markdown, which is where the reader
/// looks for it, and their translated Markdown gets the same breaks (the
/// words are not touched) so exports show them too.
abstract final class SceneGapBackfill {
  /// Bump to run the backfill again on every book.
  static const version = 2;

  static String prefsKey(String bookId) => 'scene_gaps_v${version}_$bookId';

  static final RegExp _lineAfterGap = RegExp(
    RegExp.escape(SyosetuHtmlParser.sceneGapHtml) +
        r'(<p><span id="[^"]+">[^<]{0,40})',
  );

  /// The start of each line that follows a scene break in chapter [html]
  /// as the parser writes it now, such as `<p><span id="L12">夜になった。`.
  static List<String> linesAfterGaps(String html) => [
    for (final m in _lineAfterGap.allMatches(html)) m.group(1)!,
  ];

  /// Lines after scene breaks per chapter index, from the combined file at
  /// [path]. Runs off the UI thread.
  static Future<Map<int, List<String>>> gapsOfFile(String path) =>
      Isolate.run(() async {
        final raw = await File(path).readAsString();
        final parsed = SyosetuHtmlParser().parseContent(raw);
        final result = <int, List<String>>{};
        for (var i = 0; i < parsed.chapters.length; i++) {
          final lines = linesAfterGaps(parsed.chapters[i].htmlContent);
          if (lines.isEmpty) continue;
          final index =
              int.tryParse(
                RegExp(
                      r'chapter_(\d+)$',
                    ).firstMatch(parsed.chapters[i].id)?.group(1) ??
                    '',
              ) ??
              i;
          result[index] = lines;
        }
        return result;
      });

  /// [html] with a scene break put before each of [lines] that it holds
  /// once and that has none yet.
  static String patch(String html, Iterable<String> lines) {
    var result = html;
    for (final line in lines) {
      final at = result.indexOf(line);
      if (at < 0 || result.indexOf(line, at + 1) >= 0) continue;
      if (result.substring(0, at).endsWith(SyosetuHtmlParser.sceneGapHtml)) {
        continue;
      }
      result =
          result.substring(0, at) +
          SyosetuHtmlParser.sceneGapHtml +
          result.substring(at);
    }
    return result;
  }

  /// [stored] (a translated page's source Markdown) with the scene breaks
  /// of [fresh] (the same page converted again after [patch]).
  ///
  /// Lines are matched in order by text; a stored line may be several
  /// fresh lines joined into one (see `ParagraphJoins`).
  static String gapsInto(String stored, String fresh) {
    final freshLines = BatchDocument.contentLines(
      fresh,
    ).map((l) => l.trim()).toList();
    final freshGaps = BatchDocument.sourceGaps(fresh);
    if (freshGaps.isEmpty) return stored;
    final storedGaps = BatchDocument.sourceGaps(stored);

    final gapRows = <int>{};
    var j = 0;
    var row = 0;
    for (final line in BatchDocument.contentLines(stored)) {
      final text = line.trim();
      // The fresh line this one starts with, looking a few lines ahead.
      var found = -1;
      for (var k = j; k < freshLines.length && k < j + 6; k++) {
        if (freshLines[k].isNotEmpty && text.startsWith(freshLines[k])) {
          found = k;
          break;
        }
      }
      if (found >= 0) {
        if (freshGaps.contains(found)) gapRows.add(row);
        j = found + 1;
        // Fresh lines joined into this one.
        while (j < freshLines.length &&
            freshLines[j].isNotEmpty &&
            text.contains(freshLines[j]) &&
            !freshGaps.contains(j)) {
          j++;
        }
      }
      row++;
    }
    gapRows.removeAll(storedGaps);
    if (gapRows.isEmpty) return stored;

    return withGaps(stored, gapRows);
  }

  /// Markdown [page] with a scene break (two empty lines) before each of
  /// [rows], counted from 0 among its lines with text.
  static String withGaps(String page, Set<int> rows) {
    if (rows.isEmpty) return page;
    final out = <String>[];
    var row = 0;
    for (final line in page.split('\n')) {
      if (line.trim().isNotEmpty) {
        if (rows.contains(row) && out.isNotEmpty) {
          while (out.isNotEmpty && out.last.trim().isEmpty) {
            out.removeLast();
          }
          out.addAll(['', '']);
        }
        row++;
      }
      out.add(line);
    }
    return out.join('\n');
  }

  /// Patches the stored batches of book [bookId] from its combined file at
  /// [path]. Returns how many batches changed.
  static Future<int> run(AppDatabase db, String bookId, String path) async {
    if (!await File(path).exists()) return 0;
    final gaps = await gapsOfFile(path);
    if (gaps.isEmpty) return 0;

    var changed = 0;
    await db.transaction(() async {
      final batches = await db.batchesDao.getBatchesByBook(bookId);
      for (final batch in batches) {
        if (batch.batchType != 'content') continue;
        final chapters = await db.chapterBatchJunctionDao.getChaptersForBatch(
          batch.id,
        );
        final lines = [for (final c in chapters) ...?gaps[c.chapterIndex]];
        if (lines.isEmpty) continue;

        final originalText = patch(batch.originalText, lines);
        final patchedPages = PreparedBatch.splitBatchPages(originalText);

        var sourceMarkdown = batch.sourceMarkdown;
        var translatedMarkdown = batch.translatedMarkdown;
        var translatedText = batch.translatedText;
        final stored = _decode(sourceMarkdown);
        final translated = _decode(translatedMarkdown);
        if (stored != null && stored.isNotEmpty) {
          final fresh = PreparedBatch.fromPages(patchedPages).sourcePages;
          final sources = [
            for (var i = 0; i < stored.length; i++)
              switch (stored[i]) {
                final String page when i < fresh.length => gapsInto(
                  page,
                  fresh[i],
                ),
                final other => other,
              },
          ];
          if (jsonEncode(sources) != jsonEncode(stored)) {
            sourceMarkdown = jsonEncode(sources);
          }
          // The translation follows its source line for line, so it gets
          // the same breaks; export then shows them too.
          if (translated != null && translated.isNotEmpty) {
            final pages = <String?>[
              for (var i = 0; i < translated.length; i++)
                switch ((
                  translated[i],
                  i < sources.length ? sources[i] : null,
                )) {
                  (final String page, final String source) => withGaps(
                    page,
                    BatchDocument.sourceGaps(source),
                  ),
                  (final String page, _) => page,
                  _ => null,
                },
            ];
            if (jsonEncode(pages) != jsonEncode(translated)) {
              translatedMarkdown = jsonEncode(pages);
              translatedText = TranslationEngine.renderBatch(
                patchedPages,
                pages,
              );
            }
          }
        }

        if (originalText == batch.originalText &&
            sourceMarkdown == batch.sourceMarkdown &&
            translatedMarkdown == batch.translatedMarkdown) {
          continue;
        }
        await (db.update(
          db.batches,
        )..where((b) => b.id.equals(batch.id))).write(
          BatchesCompanion(
            originalText: Value(originalText),
            sourceMarkdown: Value(sourceMarkdown),
            translatedMarkdown: Value(translatedMarkdown),
            translatedText: Value(translatedText),
          ),
        );
        changed++;
      }
    });
    return changed;
  }

  static List<Object?>? _decode(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return null;
      return decoded;
    } on FormatException {
      return null;
    }
  }
}
