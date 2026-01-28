import 'dart:convert';
import 'dart:math';

import 'package:epubx/epubx.dart';
import '../models/glossary.dart' as glossary_models;
import '../models/translation_session.dart';
import 'ai_service.dart';
import 'glossary_yaml.dart';
import 'epub_pipeline.dart';
import 'translation_engine.dart';

class TranslationOrchestrator {
  final AIService aiService;
  final GlossaryYaml glossaryYaml;
  final TranslationEngine translationEngine;
  final bool useFakeTranslation;

  TranslationSession? currentSession;

  TranslationOrchestrator({
    required this.aiService,
    required this.glossaryYaml,
    this.useFakeTranslation = false,
    TranslationEngine? translationEngine,
  }) : translationEngine = translationEngine ?? TranslationEngine();

  String _mergeTranslatedHtml(TranslatableChapter chapter, String translated, String bookTitle, Map<String, String> translatedTitles) {
    final sanitized = _stripProlog(translated);
    // If the translation includes full HTML, extract body; otherwise treat as body-only
    String body = sanitized;
    final bodyRegex =
        RegExp(r'<body[^>]*>([\s\S]*?)</body>', caseSensitive: false);
    final match = bodyRegex.firstMatch(sanitized);
    if (match != null) {
      body = match.group(1) ?? sanitized;
    } else {
    }
    // Preserve structural whitespace: ensure a newline after closing </p> tags when missing
    body = _ensureParagraphLineBreaks(body);
    // For pages with translated titles, inject them as <h1> at the top (only for chapters, not front matter)
    final translatedTitle = translatedTitles[chapter.id];
    if (translatedTitle != null && translatedTitle.isNotEmpty && chapter.pageType == 'chapter') {
      print('Injecting translated title for $chapter.id: "$translatedTitle" (original: "${chapter.title}")');
      body = '<h1>${_escape(translatedTitle)}</h1>\n$body';
    }
    final merged = '${chapter.htmlPrefix}$body${chapter.htmlSuffix}';
    // Always set document <title> to the overall book title for consistency
    return _ensureXhtml(merged, bookTitle);
  }

  String _ensureXhtml(String html, String title) {
    final lower = html.toLowerCase();
    final hasHtmlTag = lower.contains('<html') && lower.contains('</html>');
    
    if (hasHtmlTag) {
      // HTML structure exists; update title and inject CSS
      return _updateTitleAndCss(html, title);
    }
    
    // No HTML structure; wrap with template and CSS
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${_escape(title)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="style/book.css"/>\n'
        '</head>\n'
        '<body>\n'
        '$html\n'
        '</body>\n'
        '</html>';
  }

  String _updateTitleAndCss(String html, String title) {
    var updated = html;
    
    // Update <title> tag if it exists
    final titleRegex = RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false);
    if (titleRegex.hasMatch(updated)) {
      updated = updated.replaceFirst(titleRegex, '<title>${_escape(title)}</title>');
    } else {
      // Look for <html> or <head> tags to insert after
      final htmlRegex = RegExp(r'<html[^>]*>', caseSensitive: false);
      final headRegex = RegExp(r'<head[^>]*>', caseSensitive: false);
      if (headRegex.hasMatch(updated)) {
        final headMatch = headRegex.firstMatch(updated)!;
        final insertPos = headMatch.end;
        updated = '${updated.substring(0, insertPos)}\n<title>${_escape(title)}</title>${updated.substring(insertPos)}';
      } else if (htmlRegex.hasMatch(updated)) {
        final htmlMatch = htmlRegex.firstMatch(updated)!;
        final insertPos = htmlMatch.end;
        updated = '${updated.substring(0, insertPos)}\n<head>\n<title>${_escape(title)}</title>\n</head>${updated.substring(insertPos)}';
      } else {
        // No HTML structure; prepend title
        updated = '<title>${_escape(title)}</title>\n$updated';
      }
    }
    
    // Remove all existing stylesheet links and their whitespace to avoid conflicting CSS filenames
    final linkPattern = RegExp('<link[^>]*rel\\s*=\\s*["\']?stylesheet[^>]*>\\s*', caseSensitive: false);
    updated = updated.replaceAll(linkPattern, '');
    
    // Insert our stylesheet before </head>, cleaning up any excess whitespace
    final headCloseRegex = RegExp(r'\s*</head>', caseSensitive: false);
    if (headCloseRegex.hasMatch(updated)) {
      updated = updated.replaceFirst(
        headCloseRegex,
        '<link rel="stylesheet" type="text/css" href="style/book.css"/>\n</head>',
      );
    }
    
    // Normalize language attributes on <html> to English
    final htmlOpenTag = RegExp(r'<html\b[^>]*>', caseSensitive: false);
    final match = htmlOpenTag.firstMatch(updated);
    if (match != null) {
      var tag = match.group(0)!;
      // Replace existing xml:lang and lang values
      tag = tag.replaceAll(RegExp(r'xml:lang\s*=\s*"[^"]*"', caseSensitive: false), 'xml:lang="en"');
      tag = tag.replaceAll(RegExp(r'\blang\s*=\s*"[^"]*"', caseSensitive: false), 'lang="en"');
      // If missing, add xml:lang and lang
      if (!RegExp(r'xml:lang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' xml:lang="en">');
      }
      if (!RegExp(r'\blang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' lang="en">');
      }
      updated = updated.replaceRange(match.start, match.end, tag);
    }
    
    return updated;
  }

  String _escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  String _stripProlog(String html) {
    var cleaned = html;
    cleaned = cleaned.replaceAll(RegExp(r'<\?xml[^>]*\?>', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '');
    return cleaned.trimLeft();
  }

  /// Ensure a newline follows closing </p> when it is immediately followed by non-whitespace.
  String _ensureParagraphLineBreaks(String html) {
    return html.replaceAll(RegExp(r'</p>(?!\s)', caseSensitive: false), '</p>\n');
  }

  Future<glossary_models.TranslatedBook> translateBook({
    required EpubBook book,
    required List<glossary_models.GlossaryEntry> glossary,
    required glossary_models.BookSummary summary,
    required void Function(double progress, String status) onProgress,
    required void Function() onApiCall,
    required Future<void> Function(
            String chapterId,
            int chapterIndex,
            String title,
            String translatedTitle,
            String translatedHtml,
            String summaryText,
            Map<int, String> footnotes,
            List<String> imageRefs,
            String pageType,
            int pageIndex,
            String? originalFilename)
        onChapterTranslated,
    required Future<void> Function(List<glossary_models.GlossaryEntry> entries, List<glossary_models.GlossaryEntry> englishOnlyEntries)
        onGlossaryUpdate,
    Set<int>? chapterRange, // Set of batch indices to translate, null = all
    Map<String, String>? preTranslatedMeta, // Optional pre-translated metadata to skip re-translation
    Map<String, String>? existingTitles, // Optional map of page id -> translated title from previous batches
    required void Function(Map<String, String> translatedTitles) onTitlesTranslated,
  }) async {
    onProgress(0.02, 'Reading book metadata');
    final originalTitle = book.Title ?? 'Unknown';
    final originalAuthor = book.Author ?? 'Unknown';
    
    // Use pre-translated metadata if provided, otherwise initialize with originals
    final translatedMeta = preTranslatedMeta ?? {
      'title': originalTitle,
      'author': originalAuthor,
    };

    onProgress(0.05, 'Parsing EPUB and extracting pages');
    final pipeline = EpubPipeline(book: book);

    // Build dynamic token-based batches from all pages
    final translationBatches = await pipeline.buildTranslationBatches();
    
    if (translationBatches.isEmpty) {
      onProgress(1.0, 'No pages found in EPUB');
      return glossary_models.TranslatedBook(
        translatedTitle: translatedMeta['title'] ?? originalTitle,
        translatedAuthor: translatedMeta['author'] ?? originalAuthor,
        overallSummary: '',
        chapterCount: 0,
      );
    }

    // Build page map for quick lookup during translation
    final frontMatter = await pipeline.extractFrontMatter();
    final chapters = await pipeline.extractChapters();
    final allPages = [...frontMatter, ...chapters];
    
    // Create sub-pages for splitting (duplicate logic from buildTranslationBatches)
    const int maxBatchSizeBytes = 15000;
    final allSubPages = <TranslatableChapter>[];
    for (final page in allPages) {
      if (page.htmlContent.length <= maxBatchSizeBytes) {
        allSubPages.add(page);
      } else {
        final brRegex = RegExp(r'<br\s*/?>', caseSensitive: false);
        final parts = page.htmlContent.split(brRegex);
        if (parts.length <= 1) {
          allSubPages.add(page);
        } else {
          final subContents = <String>[];
          var currentContent = '';
          for (int i = 0; i < parts.length; i++) {
            currentContent += parts[i];
            if (i < parts.length - 1) {
              currentContent += '<br/>';
            }
            if (currentContent.length >= maxBatchSizeBytes || i == parts.length - 1) {
              if (currentContent.isNotEmpty) {
                subContents.add(currentContent);
                currentContent = '';
              }
            }
          }
          for (int i = 0; i < subContents.length; i++) {
            final subId = subContents.length > 1 ? '${page.id}_part_${i + 1}' : page.id;
            final subTitle = subContents.length > 1 ? '${page.title} (Part ${i + 1})' : page.title;
            allSubPages.add(TranslatableChapter(
              id: subId,
              title: subTitle,
              htmlContent: subContents[i],
              htmlPrefix: page.htmlPrefix,
              htmlSuffix: page.htmlSuffix,
              imageRefs: page.imageRefs,
              pageType: page.pageType,
              sourceHref: page.sourceHref,
              originalFilename: page.originalFilename,
            ));
          }
        }
      }
    }
    
    final pageMap = <String, TranslatableChapter>{
      for (final page in allSubPages) page.id: page
    };
    // Track global index for each page to maintain proper ordering
    final pageIndices = <String, int>{
      for (int i = 0; i < allPages.length; i++) allPages[i].id: i
    };
    final chapterCount = chapters.length;

    final allFootnotes = <int, String>{};
    int footnoteCounter = 0;
    final priorSummaries = <String>[];
    // Initialize with existing titles from previous batches, if provided
    final translatedTitles = <String, String>{...?existingTitles}; // page id -> translated title
    print('DEBUG: Initialized translatedTitles with ${translatedTitles.length} existing titles');
    if (translatedTitles.isNotEmpty) {
      print('DEBUG: Existing titles: ${translatedTitles.keys.take(5).join(", ")}...');
    }

    // Determine batches to translate
    final batchesToTranslate = chapterRange ?? Set<int>.from(List.generate(translationBatches.length, (i) => i));

    int pagesCompleted = 0;
    int skippedBatches = 0;

    // Only translate titles that are missing from database
    final chapterPages = chapters; // Only translate chapter titles, not front matter
    final pagesNeedingTitles = chapterPages.where((p) => !translatedTitles.containsKey(p.id)).toList();
    final needsTitleTranslation = pagesNeedingTitles.isNotEmpty;
    
    if (needsTitleTranslation) {
      onProgress(0.06, 'Translating missing page titles...');
      print('DEBUG: Need to translate ${pagesNeedingTitles.length} missing titles.');
      
      try {
        // Build list of page titles to translate
        final titlesList = StringBuffer();
        for (final page in pagesNeedingTitles) {
          titlesList.writeln('PAGE ${page.id}: ${page.title}');
        }

        print('DEBUG: Titles to translate:');
        print(titlesList.toString());

        final titleSystemPrompt = '''You are a professional translator specializing in light novel titles and character names.

Your task is to translate Japanese titles and names to natural English equivalents.

INSTRUCTIONS:
- Translate each title to fluent, natural English
- Keep honorifics attached to names (e.g., "Wilbert-sama" stays "Wilbert-sama")
- For titles/roles, translate to appropriate English (e.g., "maou" → "demon lord")
- Maintain the same tone and style as the original
- Respond ONLY with valid JSON in the exact format specified

IMPORTANT: Do not include any explanatory text, markdown formatting, or additional content. Only return the JSON object.''';

        final titleUserPrompt = '''Translate the following titles and names to English. Respond ONLY with JSON:

{
  "page_titles": [
    {"id": "<page id>", "title": "<translated title>"}
  ]
}

Titles to translate:
${titlesList.toString()}
''';

        final titleResponse = useFakeTranslation
            ? _fakeGenerateMetaJson(
                bookTitle: originalTitle,
                bookAuthor: originalAuthor,
                pages: pagesNeedingTitles,
              )
            : await aiService.generateCompletion(
                messages: [
                  {'role': 'system', 'content': titleSystemPrompt},
                  {'role': 'user', 'content': titleUserPrompt},
                ],
                maxTokens: 3000,
                temperature: 0.3,
              );
        onApiCall();

        print('DEBUG: Title translation response: $titleResponse');

        try {
          final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(titleResponse);
          if (jsonMatch != null) {
            final data = jsonDecode(jsonMatch.group(0)!);

            // Store all translated page titles for reuse
            if (data['page_titles'] is List) {
              for (final pt in data['page_titles']) {
                if (pt is Map && pt['id'] != null && pt['title'] != null) {
                  final id = pt['id'] as String;
                  String? title;
                  final titleValue = pt['title'];
                  if (titleValue is String) {
                    title = titleValue;
                  } else if (titleValue is List) {
                    // Handle case where title is returned as a list (join elements)
                    title = titleValue.join(' ');
                  } else {
                    // Convert to string if possible
                    title = titleValue?.toString();
                  }
                  if (title != null) {
                    translatedTitles[id] = title;
                    print('Translated title for $id: "$title"');
                    
                    // Check if title appears to be untranslated (contains Japanese characters)
                    final hasJapanese = RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(title);
                    if (hasJapanese) {
                      print('WARNING: Title for $id appears to be untranslated (contains Japanese characters): "$title"');
                    }
                  }
                }
              }
              print('Total translated page titles: ${translatedTitles.length}');
            }
          }
        } catch (e) {
          print('Error parsing title response: $e');
        }

        // Check if titles appear to be properly translated
        int untranslatedCount = 0;
        for (final entry in translatedTitles.entries) {
          if (RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(entry.value)) {
            untranslatedCount++;
          }
        }
        
        if (untranslatedCount > translatedTitles.length / 2) {
          print('WARNING: $untranslatedCount/${translatedTitles.length} titles appear untranslated. Falling back to fake translation for titles.');
          // Fall back to fake translation for all titles
          final fakeResponse = _fakeGenerateMetaJson(
            bookTitle: originalTitle,
            bookAuthor: originalAuthor,
            pages: chapterPages,
          );
          final fakeData = jsonDecode(fakeResponse);
          if (fakeData['page_titles'] is List) {
            for (final pt in fakeData['page_titles']) {
              if (pt is Map && pt['id'] != null && pt['title'] != null) {
                final id = pt['id'] as String;
                String? title;
                final titleValue = pt['title'];
                if (titleValue is String) {
                  title = titleValue;
                } else if (titleValue is List) {
                  // Handle case where title is returned as a list (join elements)
                  title = titleValue.join(' ');
                } else {
                  // Convert to string if possible
                  title = titleValue?.toString();
                }
                if (title != null) {
                  translatedTitles[id] = title;
                  print('Fallback translated title for $id: "$title"');
                }
              }
            }
          }
        }
        
        // Fallback: if translated title is empty, use original
        for (final id in translatedTitles.keys) {
          if (translatedTitles[id] == null || translatedTitles[id]!.isEmpty) {
            final originalPage = chapterPages.where((p) => p.id == id).firstOrNull;
            if (originalPage != null) {
              translatedTitles[id] = originalPage.title;
              print('Using original title for $id: "${originalPage.title}"');
            }
          }
        }
        
        // Set translated titles for sub-pages to match their original chapter title
        for (final page in allSubPages) {
          if (page.id.contains('_part_')) {
            final originalId = page.id.replaceAll(RegExp(r'_part_\d+$'), '');
            final translatedOriginal = translatedTitles[originalId];
            if (translatedOriginal != null) {
              translatedTitles[page.id] = translatedOriginal;
            } else {
              // Fallback to original title without part
              translatedTitles[page.id] = page.title.replaceAll(RegExp(r' \(Part \d+\)$'), '');
            }
          }
        }
      } catch (e) {
        print('Error translating titles: $e');
      }
    } else {
      onProgress(0.06, 'Using existing translated titles...');
      print('DEBUG: Already have all ${translatedTitles.length} titles from database');
      
      // Use pre-translated book metadata if provided
      if (preTranslatedMeta != null) {
        if (preTranslatedMeta['title'] != null) {
          translatedMeta['title'] = preTranslatedMeta['title']!;
        }
        if (preTranslatedMeta['author'] != null) {
          translatedMeta['author'] = preTranslatedMeta['author']!;
        }
      }
    }

    // Notify that titles are ready
    onTitlesTranslated(translatedTitles);

    // If batchesToTranslate is empty, skip content translation (metadata-only mode)
    if (batchesToTranslate.isEmpty) {
      onProgress(1.0, 'Metadata translation complete');
      return glossary_models.TranslatedBook(
        translatedTitle: translatedMeta['title'] ?? originalTitle,
        translatedAuthor: translatedMeta['author'] ?? originalAuthor,
        overallSummary: summary.overall,
        chapterCount: chapterCount,
      );
    }

    // Translate each batch
    for (final batchIdx in batchesToTranslate) {
      final batch = translationBatches[batchIdx];

      // Check for pause/resume
      while (currentSession?.isPaused ?? false) {
        await Future.delayed(const Duration(milliseconds: 500));
      }

      if (currentSession?.isCancelled ?? false) {
        onProgress(1.0, 'Translation cancelled');
        break;
      }

      final progressBase = 0.1 + (pagesCompleted / batchesToTranslate.length) * 0.75;
      onProgress(progressBase, 'Translating batch ${batchIdx + 1}/${translationBatches.length}: ${batch.label}...');

      // Combine all pages in this batch
      final batchPages = batch.pageIds.map((id) {
        final page = pageMap[id];
        return page;
      }).whereType<TranslatableChapter>().toList();
      
      if (batchPages.isEmpty) {
        skippedBatches++;
        continue;
      }
      
      final combinedContent = StringBuffer();
      for (final page in batchPages) {
        combinedContent
          ..writeln('PAGE ${page.id}')
          ..writeln('TITLE: ${page.title}')
          ..writeln(_stripRubyAnnotations(page.htmlContent))
          ..writeln('END PAGE ${page.id}')
          ..writeln();
      }

      final relevantGlossary = TranslationEngine.filterRelevantGlossary(
        japaneseText: combinedContent.toString(),
        fullGlossary: glossary,
      );

      // Identify English-only entries (entries with empty term)
      final englishOnlyEntries = glossary.where((e) => e.term.isEmpty && e.preferredEnglish.isNotEmpty).toList();

      final systemPrompt = translationEngine.buildSystemPrompt(
        glossary: relevantGlossary,
        overallSummary: summary.overall,
        priorChapterSummaries: priorSummaries,
      );

      final englishOnlySection = englishOnlyEntries.isNotEmpty
          ? '\nEnglish-only glossary entries (no Japanese term yet): ${englishOnlyEntries.map((e) => e.preferredEnglish).join(', ')}. If any of these appear in your translation, identify their Japanese equivalents from the source text and include them in glossary_entries.'
          : '';

      final userPrompt = '''Translate EPUB pages to English. Respond ONLY with valid JSON. Do not add text, markdown, or explanations.

JSON format:
{
  "pages": [
    {"id": "page_id", "translated_html": "html_string", "summary": "summary_text", "footnotes": {}}
  ],
  "glossary_entries": [
    {"term": "jp", "reading": "reading", "preferred_en": "en", "pos": "pos", "notes": "notes"}
  ]
}

Rules (strictly follow):
- Use exact page IDs from input.
- Translate body content only; keep all HTML tags, attributes, and structure intact.
- Preserve placeholders like {{IMG:0}}.
- Output valid XHTML; close all tags.
- Use empty strings/objects for missing fields.
$englishOnlySection

IMPORTANT: End your response with "TRANSLATION_JSON_COMPLETE" on a new line after the JSON.

Pages to translate:
$combinedContent.toString()
''';


      try {
        final response = useFakeTranslation
            ? _fakeGenerateContentJson(batchPages)
            : await aiService.generateCompletion(
                messages: [
                  {'role': 'system', 'content': systemPrompt},
                  {'role': 'user', 'content': userPrompt},
                ],
                maxTokens: 16384, // Increased for batch translations with multiple pages
                temperature: 0.6,
              );
        onApiCall();

        print('DEBUG: Batch $batchIdx AI response: $response');

        final glossaryEntries = <glossary_models.GlossaryEntry>[];
        final batchSummaries = <String>[];

        dynamic data;
        try {
          data = jsonDecode(response);
        } catch (e) {
          
          // If direct parse fails, try to extract JSON from markdown code blocks or text
          var cleaned = response.replaceAll(RegExp(r'^```json\s*', multiLine: true), '');
          cleaned = cleaned.replaceAll(RegExp(r'^```\s*$', multiLine: true), '');
          cleaned = cleaned.trim();
          
          // Try parsing the cleaned version
          try {
            data = jsonDecode(cleaned);
          } catch (e2) {
            
            // Last resort: find JSON object with brace counting
            int firstBrace = cleaned.indexOf('{');
            if (firstBrace != -1) {
              int braceCount = 0;
              int endPos = firstBrace;
              
              for (int i = firstBrace; i < cleaned.length; i++) {
                if (cleaned[i] == '{') braceCount++;
                if (cleaned[i] == '}') braceCount--;
                
                if (braceCount == 0) {
                  endPos = i + 1;
                  break;
                }
              }
              
              if (endPos > firstBrace) {
                String jsonStr = cleaned.substring(firstBrace, endPos);
                try {
                  data = jsonDecode(jsonStr);
                } catch (e3) {
                  print('[BATCH LOOP] ERROR: Failed to parse JSON for batch $batchIdx after all attempts. Skipping batch.');
                  skippedBatches++;
                  continue;
                }
              }
            } else {
              print('[BATCH LOOP] ERROR: No JSON found in response for batch $batchIdx. Skipping batch.');
              skippedBatches++;
              continue;
            }
          }
        }
        
        if (data == null) {
          print('[BATCH LOOP] ERROR: Parsed data is null for batch $batchIdx. Skipping batch.');
          skippedBatches++;
          continue;
        }

        // Check for completion marker to ensure response wasn't truncated by token limits
        if (!response.contains('TRANSLATION_JSON_COMPLETE')) {
          print('[BATCH LOOP] ERROR: Response appears truncated - missing completion marker. Skipping batch $batchIdx');
          skippedBatches++;
          continue;
        }

        if (data['glossary_entries'] is List) {
          for (final entry in data['glossary_entries']) {
            if (entry is Map && entry['term'] != null && entry['preferred_en'] != null) {
              glossaryEntries.add(glossary_models.GlossaryEntry(
                term: entry['term'] as String,
                reading: entry['reading'] as String?,
                partOfSpeech: entry['pos'] as String?,
                preferredEnglish: entry['preferred_en'] as String,
                notes: entry['notes'] as String?,
                priority: 50,
              ));
            }
          }
        }

        // Validate that we have data for all pages in the batch
        final pagesToProcess = data['pages'] as List? ?? [];
        final expectedPageIds = batchPages.map((p) => p.id).toSet();
        final receivedPageIds = pagesToProcess.map((p) => p['id'] as String?).whereType<String>().toSet();
        
        if (receivedPageIds.length != expectedPageIds.length || 
            !expectedPageIds.containsAll(receivedPageIds)) {
          print('[BATCH LOOP] ERROR: Incomplete response for batch $batchIdx. Expected ${expectedPageIds.length} pages, got ${receivedPageIds.length}');
          print('[BATCH LOOP] Expected: $expectedPageIds');
          print('[BATCH LOOP] Received: $receivedPageIds');
          continue; // Skip this batch entirely
        }

        // Collect all batch data before saving to database
        final batchChapterData = <Map<String, dynamic>>[];
        final batchFootnotes = <int, String>{};

        for (final p in pagesToProcess) {
          final id = p['id'] as String?;
          if (id == null) {
            continue;
          }
          final page = pageMap[id];
          if (page == null) {
            continue;
          }

          var translatedHtml = _mergeTranslatedHtml(
            page,
            (p['translated_html'] as String?) ?? '',
            translatedMeta['title'] ?? originalTitle,
            translatedTitles,
          );

          // Enforce honorific preservation as a safety net
          // translatedHtml = TranslationEngine.enforceHonorifics(translatedHtml);

          // In fake translation mode, restore image placeholders to actual <img> tags
          if (useFakeTranslation) {
            translatedHtml = EpubPipeline.restoreImages(
              translatedHtml,
              page.imageRefs,
              rebaseRelative: false,
            );
          }

          final pageFootnotes = <int, String>{};
          if (p['footnotes'] is Map) {
            for (final entry in (p['footnotes'] as Map).entries) {
              final fid = int.tryParse(entry.key.toString());
              if (fid != null) {
                footnoteCounter++;
                final footnoteKey = footnoteCounter;
                pageFootnotes[footnoteKey] = entry.value.toString();
                batchFootnotes[footnoteKey] = entry.value.toString();
              }
            }
          }

          final pageSummary = (p['summary'] as String?) ?? '';
          if (pageSummary.isNotEmpty) batchSummaries.add(pageSummary);

          // Use global page index from allPages to maintain correct ordering across batches
          final originalId = page.id.replaceAll(RegExp(r'_part_\d+$'), '');
          final pageIdx = pageIndices[originalId] ?? 0;

          batchChapterData.add({
            'id': page.id,
            'originalId': originalId,
            'index': pageIdx,
            'title': page.title.replaceAll(RegExp(r' \(Part \d+\)$'), ''), // Remove part suffix for consistency
            'translatedTitle': translatedTitles[page.id] ?? page.title.replaceAll(RegExp(r' \(Part \d+\)$'), ''),
            'translatedHtml': translatedHtml,
            'summary': pageSummary,
            'footnotes': pageFootnotes,
            'imageRefs': page.imageRefs,
            'pageType': page.pageType,
            'originalFilename': page.originalFilename,
          });
        }

        // Group sub-pages by original page id and merge their data
        final mergedChapterData = <String, Map<String, dynamic>>{};
        for (final chapterData in batchChapterData) {
          final originalId = chapterData['originalId'] as String;
          
          if (!mergedChapterData.containsKey(originalId)) {
            mergedChapterData[originalId] = {
              'id': originalId,
              'index': chapterData['index'],
              'title': chapterData['title'].replaceAll(RegExp(r' \(Part \d+\)$'), ''), // Remove part suffix from title
              'translatedTitle': chapterData['translatedTitle'].replaceAll(RegExp(r' \(Part \d+\)$'), ''), // Remove part suffix
              'translatedHtml': '',
              'summary': '',
              'footnotes': <int, String>{},
              'imageRefs': chapterData['imageRefs'],
              'pageType': chapterData['pageType'],
              'originalFilename': chapterData['originalFilename'],
            };
          }
          
          // Merge data
          final merged = mergedChapterData[originalId]!;
          merged['translatedHtml'] += chapterData['translatedHtml'];
          if (merged['summary'].isNotEmpty && chapterData['summary'].isNotEmpty) {
            merged['summary'] += ' ';
          }
          merged['summary'] += chapterData['summary'];
          (merged['footnotes'] as Map<int, String>).addAll(chapterData['footnotes']);
        }

        // Save each page to database
        for (final chapterData in batchChapterData) {
          try {
            await onChapterTranslated(
              chapterData['id'],
              chapterData['index'],
              chapterData['title'],
              chapterData['translatedTitle'],
              chapterData['translatedHtml'],
              chapterData['summary'],
              chapterData['footnotes'],
              chapterData['imageRefs'],
              chapterData['pageType'],
              chapterData['index'],
              chapterData['originalFilename'],
            );
            pagesCompleted++;
          } catch (e) {
            print('Error saving chapter ${chapterData['id']} to database: $e');
          }
        }

        // Update footnotes counter
        allFootnotes.addAll(batchFootnotes);

        if (glossaryEntries.isNotEmpty || englishOnlyEntries.isNotEmpty) {
          await onGlossaryUpdate(glossaryEntries, englishOnlyEntries);
        }

        if (batchSummaries.isNotEmpty) {
          priorSummaries.addAll(batchSummaries);
        }
      } catch (e, stackTrace) {
        print('[BATCH LOOP] ERROR translating batch $batchIdx: $e');
        print('[BATCH LOOP] Stack trace: $stackTrace');
      }
    }

    print('Translation complete. Processed ${batchesToTranslate.length - skippedBatches} batches, skipped $skippedBatches batches due to errors.');

    onProgress(0.9, 'Building final EPUB with footnotes and images');

    // Build overall book summary from chapter summaries
    final overallSummary = priorSummaries.take(3).join(' ');

    // Return translated book metadata
    return glossary_models.TranslatedBook(
      translatedTitle: translatedMeta['title'] ?? originalTitle,
      translatedAuthor: translatedMeta['author'] ?? originalAuthor,
      overallSummary: overallSummary,
      chapterCount: chapterCount,
    );
  }

  // --- Fake translation helpers (for debugging) ---
  String _fakeGenerateMetaJson({
    required String bookTitle,
    required String bookAuthor,
    required List<TranslatableChapter> pages,
  }) {
    final pageTitles = pages
        .map((p) => {
              'id': p.id,
              'title': _pseudoTranslateText(p.title),
            })
        .toList();
    final obj = {
      'page_titles': pageTitles,
    };
    return jsonEncode(obj);
  }

  String _fakeGenerateContentJson(List<TranslatableChapter> pages) {
    final outPages = pages
        .map((p) => {
              'id': p.id,
              // Restore images early in fake mode so image-only pages keep their <p><img> blocks.
              'translated_html': _pseudoTranslateHtmlBody(
                EpubPipeline.restoreImages(p.htmlContent, p.imageRefs),
              ),
              'summary': 'Fake summary for ${p.title}',
              'footnotes': <String, String>{},
            })
        .toList();
    final obj = {
      'pages': outPages,
      'glossary_entries': <Map<String, dynamic>>[],
    };
    return '${jsonEncode(obj)}\nTRANSLATION_JSON_COMPLETE';
  }

  /// Strip ruby annotations from HTML, keeping only the base text
  static String _stripRubyAnnotations(String html) {
    var cleaned = html;
    // Remove <rt> tags and their content
    cleaned = cleaned.replaceAll(RegExp(r'<rt[^>]*>.*?</rt>', caseSensitive: false), '');
    // Remove <ruby> tags
    cleaned = cleaned.replaceAll(RegExp(r'<ruby[^>]*>', caseSensitive: false), '');
    // Remove </ruby> tags
    cleaned = cleaned.replaceAll(RegExp(r'</ruby>', caseSensitive: false), '');
    // Remove <rp> tags and their content (fallback text)
    cleaned = cleaned.replaceAll(RegExp(r'<rp[^>]*>.*?</rp>', caseSensitive: false), '');
    return cleaned;
  }

  String _pseudoTranslateHtmlBody(String body) {
    // Remove ruby annotations: strip <rt>...</rt> and <ruby></ruby> tags
    var cleaned = body.replaceAll(RegExp(r'<rt[^>]*>.*?</rt>', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'<ruby[^>]*>', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'</ruby>', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'<rp[^>]*>.*?</rp>', caseSensitive: false), '');
    
    // Preserve all HTML tags exactly; only pseudo-translate text content between tags
    final buf = StringBuffer();
    int pos = 0;
    final tagRegex = RegExp(r'<[^>]+>');
    
    for (final match in tagRegex.allMatches(cleaned)) {
      // Write any text before this tag
      if (match.start > pos) {
        buf.write(_pseudoTranslateText(cleaned.substring(pos, match.start)));
      }
      // Write the tag itself unchanged
      buf.write(match.group(0));
      pos = match.end;
    }
    
    // Write remaining text after last tag
    if (pos < cleaned.length) {
      buf.write(_pseudoTranslateText(cleaned.substring(pos)));
    }
    
    final result = buf.toString();
    return result;
  }

  String _pseudoTranslateText(String s) {
    // Preserve placeholders like {{IMG:0}} and all whitespace (newlines, spaces)
    final segments = s.split(RegExp(r'(\{\{IMG:\d+\}\})'));
    final out = StringBuffer();
    for (final seg in segments) {
      final placeholderMatch = RegExp(r'^\{\{IMG:\d+\}\}$');
      if (placeholderMatch.hasMatch(seg)) {
        out.write(seg);
        continue;
      }
      // Replace only Japanese characters; preserve everything else including whitespace and newlines
      out.write(seg.replaceAllMapped(
        RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]'),
        (m) => _randSyllable(),
      ));
    }
    return out.toString();
  }

  static const List<String> _syllables = [
    'la', 'le', 'li', 'lo', 'lu', 'ra', 're', 'ri', 'ro', 'ru',
    'ka', 'ke', 'ki', 'ko', 'ku', 'ta', 'te', 'ti', 'to', 'tu',
  ];
  final _rand = Random();
  String _randSyllable() => _syllables[_rand.nextInt(_syllables.length)];

  /// Start a new translation session
  void startSession(String sessionId, int totalChapters) {
    currentSession = TranslationSession(
      sessionId: sessionId,
      totalChapters: totalChapters,
    );
  }

  /// Pause the current translation session
  void pauseSession() {
    if (currentSession != null && !currentSession!.isPaused) {
      currentSession!.pause();
    }
  }

  /// Resume a paused translation session
  void resumeSession() {
    if (currentSession != null && currentSession!.isPaused) {
      currentSession!.resume();
    }
  }

  /// Cancel the current translation session
  void cancelSession() {
    if (currentSession != null) {
      currentSession!.cancel();
    }
  }

  /// Get current session state
  TranslationSession? getSession() => currentSession;
}
