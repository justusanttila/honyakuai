import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:epubx/epubx.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'services/ai_service.dart';
import 'services/glossary_yaml.dart';
import 'services/epub_pipeline.dart';
import 'services/glossary_repository.dart';
import 'services/translation_orchestrator.dart';
import 'services/translation_engine.dart';
import 'services/settings_service.dart';
import 'services/cost_estimator.dart';
import 'models/glossary.dart' as glossary_models;
import 'models/translation_batch.dart';
import 'db/app_database.dart';
import 'services/epub_exporter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = SettingsService();
  await settings.init();
  runApp(TranslatorApp(settingsService: settings));
}

class TranslatorApp extends StatelessWidget {
  final SettingsService settingsService;

  const TranslatorApp({super.key, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Novel Translator',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: TranslatorHomePage(settingsService: settingsService),
      debugShowCheckedModeBanner: false,
    );
  }
}

class TranslatorHomePage extends StatefulWidget {
  final SettingsService settingsService;

  const TranslatorHomePage({super.key, required this.settingsService});

  @override
  State<TranslatorHomePage> createState() => _TranslatorHomePageState();
}

class _TranslatorHomePageState extends State<TranslatorHomePage> {
  AIProvider provider = AIProvider.anthropic;
  String apiKey = '';
  String? selectedModel;
  List<String> models = [];
  String status = 'Idle';
  double progress = 0.0;
  bool translating = false;
  int apiCallCount = 0;
  PlatformFile? epubFile;
  PlatformFile? yamlFile;
  GlossaryBundle? importedGlossary;
  glossary_models.TranslatedBook? lastTranslatedBook;

  // New feature variables
  late final SettingsService _settings;
  GlossaryRepository? _glossaryRepo;
  TranslationOrchestrator? _orchestrator;
  bool useFakeTranslation = false;
  late final AppDatabase _db;
  late final GlossaryYaml glossaryYaml;

  Future<void> _initializeDatabase() async {
    _db = AppDatabase();
    await _db.initialize();
  }

  int? selectedStartBatch;
  int? selectedEndBatch;
  Set<int> selectedBatches = {}; // click-to-include style
  List<TranslationBatch> translationBatches = [];
  Set<int> translatedBatches = {}; // batches that are fully translated
  int totalChapters = 0;
  
  double estimatedCost = 0.0;
  String costDetails = '';
  bool showPauseButton = false;
  Duration elapsedTime = Duration.zero;
  late final Timer _timerUpdate;
  EpubBook? epubBook;

  // Ensure a saved path includes the expected file extension (e.g. .epub/.txt/.yaml)
  String _withExtension(String path, String expectedExt) {
    final lower = path.toLowerCase();
    final ext = expectedExt.startsWith('.') ? expectedExt : '.$expectedExt';
    if (lower.endsWith(ext)) return path;
    return path + ext;
  }

  String _escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  @override
  void initState() {
    super.initState();
    _settings = widget.settingsService;
    glossaryYaml = const GlossaryYaml();
    _initializeAsync();
  }

  Future<void> _initializeAsync() async {
    try {
      await _settings.init();

      // Load saved settings
      final savedApiKey = _settings.getApiKey();
      final savedProvider = _settings.getProvider();
      final savedModel = _settings.getSelectedModel();

      setState(() {
        if (savedApiKey != null && savedApiKey.isNotEmpty) {
          apiKey = savedApiKey;
        }
        if (savedProvider != null && savedProvider.isNotEmpty) {
          provider = AIProvider.values.firstWhere(
            (p) => p.toString() == savedProvider,
            orElse: () => AIProvider.openai,
          );
        }
        if (savedModel != null && savedModel.isNotEmpty) {
          selectedModel = savedModel;
        }
      });

      await _initializeDatabase();
      _glossaryRepo = GlossaryRepository(db: _db, yaml: glossaryYaml);
      _timerUpdate = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_orchestrator?.currentSession != null && translating) {
          setState(() {});
        }
      });
    } catch (e) {
      print('Error initializing: $e');
      // Continue without database for now
    }
  }

  @override
  void dispose() {
    _timerUpdate.cancel();
    super.dispose();
  }

  Future<void> _pickEpub() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['epub']);
    if (result != null && result.files.isNotEmpty) {
      setState(() => epubFile = result.files.first);
      await _updateChapterCount();
    }
  }

  void _clearEpub() async {
    // Reset loaded EPUB so a new book can be chosen after translation
    // Also clear database and API state to avoid duplicates
    try {
      await _db.clearTranslatedChapters();
      await _db.clearGlossary();
      await _db.clearChapterSummaries();
      await _db.clearBookMeta();
    } catch (e) {
      print('Error clearing database: $e');
    }
    
    setState(() {
      // Also clear any imported YAML glossary state
      yamlFile = null;
      importedGlossary = null;
      epubFile = null;
      epubBook = null;
      totalChapters = 0;
      translationBatches = [];
      selectedBatches = {};
      costDetails = '';
      lastTranslatedBook = null;
      apiCallCount = 0;
      estimatedCost = 0.0;
      progress = 0.0;
      elapsedTime = Duration.zero;
      _glossaryRepo = null;
      _orchestrator = null;
      status = 'EPUB removed; all data cleared';
    });
  }

  Future<void> _pickYaml() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.custom, allowedExtensions: ['yaml', 'yml']);
    if (result != null && result.files.isNotEmpty) {
      setState(() {
        yamlFile = result.files.first;
        status = 'Importing YAML...';
      });

      try {
        String content;

        // Try to read from bytes first (web platform)
        if (result.files.first.bytes != null) {
          content = utf8.decode(result.files.first.bytes!);
        }
        // Otherwise read from path (desktop platforms)
        else if (result.files.first.path != null) {
          content = await File(result.files.first.path!).readAsString();
        } else {
          setState(() =>
              status = 'Could not read YAML file: no bytes or path available');
          return;
        }

        apiCallCount = 0;
        importedGlossary = glossaryYaml.parse(content);

        // Automatically import glossary entries into the database
        if (_glossaryRepo != null && importedGlossary != null) {
          await _glossaryRepo!.importYaml(content);
          final entryCount = importedGlossary!.entries.length;
          setState(() => status = 'Imported $entryCount entries from YAML');
        } else if (importedGlossary != null) {
          // Reinitialize glossary repo if it's null but we have a parsed glossary
          try {
            // _db is initialized in initState; no null-check needed here
            _glossaryRepo ??= GlossaryRepository(db: _db, yaml: glossaryYaml);
            await _glossaryRepo!.importYaml(content);
            final entryCount = importedGlossary!.entries.length;
            setState(() => status = 'Imported $entryCount entries from YAML');
          } catch (e) {
            setState(() => status = 'Failed to initialize database for YAML import: $e');
          }
        } else {
          setState(() => status = 'YAML parsed but not imported to database');
        }
      } catch (e) {
        setState(() => status = 'YAML import failed: $e');
      }
    }
  }

  // Debug helper to validate glossary parsing without UI triggers.
  // ignore: unused_element
  Future<void> _testYamlLoading() async {
    try {
      final content = await File('test_glossary.yaml').readAsString();

      try {
        importedGlossary = glossaryYaml.parse(content);
      } catch (parseError) {
        return;
      }

      // Test the dialog loading
      final existingNames = await _db.getAllGlossary();
      final userNames =
          existingNames.where((entry) => !entry.isSystem).toList();

      final allNames = List<GlossaryEntry>.from(userNames);
      if (importedGlossary != null) {
        for (final yamlEntry in importedGlossary!.entries) {
          final existsInDb = allNames.any((dbEntry) =>
              dbEntry.term == yamlEntry.term &&
              dbEntry.preferredEn == yamlEntry.preferredEnglish);
          if (!existsInDb) {
            allNames.add(GlossaryEntry(
              term: yamlEntry.term,
              preferredEn: yamlEntry.preferredEnglish,
              reading: yamlEntry.reading,
              pos: yamlEntry.partOfSpeech,
              notes: yamlEntry.notes,
              priority: yamlEntry.priority,
              aliases: yamlEntry.aliases,
              updatedAt: DateTime.now(),
              isSystem: false,
            ));
          }
        }
      }
    } catch (e) {
    }
  }

  Future<void> _fetchModels() async {
    if (apiKey.isEmpty) return;
    try {
      await _settings.setApiKey(apiKey);
      await _settings.setProvider(provider.name);
      final fetched = await AIService.fetchModels(provider, apiKey);
      setState(() {
        models = fetched;
        selectedModel = fetched.isNotEmpty ? fetched.first : null;
      });
      if (selectedModel != null) {
        await _settings.setSelectedModel(selectedModel!);
      }
    } catch (e) {
      print('Error fetching models: $e');
      setState(() => status = 'Error fetching models: $e');
    }
  }

  Future<void> _startTranslation() async {
    if (epubFile == null || (!useFakeTranslation && (selectedModel == null || apiKey.isEmpty))) return;

    setState(() {
      translating = true;
      showPauseButton = true;
      progress = 0.0;
      status = 'Parsing EPUB';
      elapsedTime = Duration.zero;
    });

    // Initialize orchestrator
    // Use a safe placeholder model/key when running in fake mode to avoid nulls.
    final effectiveModel = useFakeTranslation
        ? (selectedModel ?? 'fake-debug-model')
        : selectedModel!;
    final effectiveKey = useFakeTranslation ? (apiKey.isNotEmpty ? apiKey : 'fake-key') : apiKey;

    _orchestrator = TranslationOrchestrator(
      aiService: AIService(
        apiKey: effectiveKey,
        provider: provider,
        model: effectiveModel,
      ),
      glossaryYaml: glossaryYaml,
      useFakeTranslation: useFakeTranslation,
    );

    // Start session tracking
    final sessionId = 'session_${DateTime.now().millisecondsSinceEpoch}';
    
    // Calculate total batches (content batches + metadata if selected)
    final hasMetadataBatch = selectedBatches.contains(-1);
    final contentBatches = selectedBatches.where((b) => b >= 0).toSet();
    
    // Check if user is trying to translate content batches without metadata
    if (contentBatches.isNotEmpty && !hasMetadataBatch) {
      final meta = await _db.getBookMeta();
      final hasMetadata = meta != null && meta.translatedTitles.isNotEmpty;
      
      if (!hasMetadata) {
        // Show warning that metadata should be translated first
        final shouldContinue = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Metadata Not Translated'),
            content: const Text(
              'The book metadata (title, author, and chapter names) has not been translated yet. '
              'It is recommended to translate the Metadata batch first for better context and consistency.\n\n'
              'Do you want to continue anyway?'
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Continue Anyway'),
              ),
            ],
          ),
        );
        
        if (shouldContinue != true) {
          setState(() {
            translating = false;
            showPauseButton = false;
            status = 'Translation cancelled';
          });
          return;
        }
      }
    }
    
    final totalBatchesToTranslate = selectedBatches.isEmpty
        ? translationBatches.length
        : contentBatches.length + (hasMetadataBatch ? 1 : 0);
    _orchestrator!.startSession(sessionId, totalBatchesToTranslate);

    Uint8List epubBytes;
    if (epubFile!.bytes != null) {
      epubBytes = epubFile!.bytes!;
    } else if (epubFile!.path != null) {
      epubBytes = await File(epubFile!.path!).readAsBytes();
    } else {
      setState(() {
        translating = false;
        showPauseButton = false;
        status = 'No EPUB data available';
      });
      return;
    }
    epubBook = await EpubReader.readBook(epubBytes);

    // Load glossary: prefer database glossary (which includes user edits) over imported YAML
    List<glossary_models.GlossaryEntry> glossaryEntries = [];
    glossary_models.BookSummary summary = const glossary_models.BookSummary();
    
    try {
      // First try to load from database (includes any edits made via Known Names dialog)
      final dbGlossaryEntries = await _db.getAllGlossary();
      if (dbGlossaryEntries.isNotEmpty) {
        glossaryEntries = dbGlossaryEntries
            .where((e) => !e.isSystem) // Exclude system honorifics (they're added automatically)
            .map((e) => glossary_models.GlossaryEntry(
              term: e.term,
              preferredEnglish: e.preferredEn,
              reading: e.reading,
              partOfSpeech: e.pos,
              notes: e.notes,
              priority: e.priority,
              aliases: e.aliases,
              lastSeenChapter: e.lastSeenChapter,
            ))
            .toList();
        print('Loaded ${glossaryEntries.length} glossary entries from database');
      }
    } catch (e) {
      print('Failed to load glossary from database: $e');
    }
    
    // If no database glossary, fall back to imported YAML
    if (glossaryEntries.isEmpty && importedGlossary != null) {
      glossaryEntries = importedGlossary!.entries;
      summary = importedGlossary!.summary;
      print('Using glossary from imported YAML (${glossaryEntries.length} entries)');
    } else if (importedGlossary != null) {
      // If we have both, use the summary from imported YAML if available
      summary = importedGlossary!.summary;
    }

    // Determine batches to translate
    Set<int>? batchesToTranslate;
    bool translateMetadata = false;
    if (selectedBatches.isNotEmpty) {
      // Check if metadata batch (-1) is selected
      translateMetadata = selectedBatches.contains(-1);
      // Filter out metadata batch and only pass content batches
      batchesToTranslate = selectedBatches.where((b) => b >= 0).toSet();
      if (batchesToTranslate.isEmpty) {
        // If only metadata selected, pass empty set (not null) to skip content translation
        batchesToTranslate = <int>{};
      }
    }

    // Check for existing translated metadata to avoid re-translation
    Map<String, String>? existingMeta;
    Map<String, String>? existingTitles;
    Map<String, String>? finalTranslatedTitles;
    BookMetadata? storedMeta;
    try {
      storedMeta = await _db.getBookMeta();
      if (storedMeta != null) {
        // Always load existing translated metadata if available
        if (storedMeta.translatedTitle != null && storedMeta.translatedAuthor != null) {
          existingMeta = {
            'title': storedMeta.translatedTitle!,
            'author': storedMeta.translatedAuthor!,
          };
        } else {
          existingMeta = {
            'title': storedMeta.title,
            'author': storedMeta.author,
          };
        }
        // Always load existing translated titles from metadata if available
        if (storedMeta.translatedTitles.isNotEmpty) {
          existingTitles = Map.from(storedMeta.translatedTitles);
          print('Loaded ${existingTitles.length} existing translated titles from metadata');
        }
      }
      
      // Fallback: Load existing translated titles from chapters if not in metadata
      if (existingTitles == null || existingTitles.isEmpty) {
        final translatedChapters = await _db.getAllTranslatedChapters();
        if (translatedChapters.isNotEmpty) {
          existingTitles = {};
          for (final chapter in translatedChapters) {
            if (chapter.translatedTitle != null && chapter.translatedTitle!.isNotEmpty) {
              existingTitles[chapter.chapterId] = chapter.translatedTitle!;
            }
          }
          print('Loaded ${existingTitles.length} existing translated titles from chapters');
        }
      }
    } catch (_) {
      // Ignore errors when checking for existing metadata
    }

    // Translate metadata only if requested and missing
    if (translateMetadata && (existingMeta == null || existingMeta['title'] == storedMeta?.title || existingMeta['author'] == storedMeta?.author)) {
      final originalTitle = epubBook!.Title ?? 'Unknown';
      final originalAuthor = epubBook!.Author ?? 'Unknown';
      if (useFakeTranslation) {
        existingMeta = {
          'title': 'Translated: $originalTitle',
          'author': 'Translated: $originalAuthor',
        };
      } else {
        existingMeta = await TranslationEngine.translateMetadata(
          aiService: _orchestrator!.aiService,
          originalTitle: originalTitle,
          originalAuthor: originalAuthor,
        );
      }
      print('Translated metadata: title="${existingMeta['title']}", author="${existingMeta['author']}"');
      
      // Save translated metadata to database
      final currentMeta = await _db.getBookMeta();
      if (currentMeta != null) {
        final updatedMeta = BookMetadata(
          title: currentMeta.title,
          author: currentMeta.author,
          updatedAt: DateTime.now(),
          overallSummary: currentMeta.overallSummary,
          translatedTitles: currentMeta.translatedTitles,
          translatedTitle: existingMeta['title'],
          translatedAuthor: existingMeta['author'],
        );
        await _db.setBookMeta(updatedMeta);
      }
    }

    final translatedBook = await _orchestrator!.translateBook(
      book: epubBook!,
      glossary: glossaryEntries,
      summary: summary,
      onApiCall: () => setState(() => apiCallCount++),
      chapterRange: batchesToTranslate,
      preTranslatedMeta: existingMeta,
      existingTitles: existingTitles,
      onTitlesTranslated: (titles) => finalTranslatedTitles = titles,
      onProgress: (value, text) {
        setState(() {
          progress = value;
          status = text;
        });
      },
      onChapterTranslated: (chapterId, chapterIndex, title, translatedTitle, translatedHtml,
          summaryText, footnotes, imageRefs, pageType, pageIndex, originalFilename) async {
        // Store chapter translation result in database
        try {
          
          // Cache into current session for immediate export without DB
          try {
            _orchestrator?.currentSession?.translatedChapters[chapterId] =
                translatedHtml;
            _orchestrator?.currentSession?.chapterSummaries[chapterId] =
                summaryText;
            _orchestrator?.currentSession?.completedChapters++;
          } catch (_) {}

          // Store summary
          await _db.upsertChapterSummary(
            ChapterSummary(
              chapterId: chapterId,
              title: title,
              summary: summaryText,
              updatedAt: DateTime.now(),
            ),
          );
          
          // Store translated chapter content with image references
          
          await _db.upsertTranslatedChapter(
            TranslatedChapter(
              chapterId: chapterId,
              chapterIndex: pageIndex,
              originalTitle: title,
              translatedTitle: translatedTitle,
              translatedHtml: translatedHtml,
              footnotes: jsonEncode(footnotes),
              imageRefs: imageRefs,
              pageType: pageType,
              translatedAt: DateTime.now(),
              originalFilename: originalFilename,
            ),
          );
          
          
        } catch (e) {
          // ignore
        }
      },
      onGlossaryUpdate: (entries, englishOnlyEntries) async {
        // Upsert new glossary entries discovered during translation
        try {
          for (final entry in entries) {
            // Check if this is an update to an existing English-only entry
            final existingEntries = await _db.getAllGlossary();
            GlossaryEntry? existingEnglishOnly;
            try {
              existingEnglishOnly = existingEntries.firstWhere(
                (e) => e.preferredEn == entry.preferredEnglish && e.term.isEmpty,
              );
            } catch (e) {
              existingEnglishOnly = null;
            }

            if (existingEnglishOnly != null) {
              // Update the existing English-only entry with the Japanese term
              existingEnglishOnly.term = entry.term;
              existingEnglishOnly.reading = entry.reading;
              existingEnglishOnly.notes = 'AI-matched from book text';
              existingEnglishOnly.updatedAt = DateTime.now();
              await _db.upsertGlossaryEntry(existingEnglishOnly);
            } else {
              // Add as new entry
              final glossaryEntry = GlossaryEntry(
                term: entry.term,
                reading: entry.reading,
                pos: entry.partOfSpeech,
                preferredEn: entry.preferredEnglish,
                notes: entry.notes,
                priority: entry.priority,
                aliases: entry.aliases,
                lastSeenChapter: null,
                isSystem: false,
                updatedAt: DateTime.now(),
              );
              await _db.upsertGlossaryEntry(glossaryEntry);
            }
          }

          // Ensure all English-only entries that were passed to the AI are preserved
          // (in case they weren't matched in this batch)
          for (final englishOnly in englishOnlyEntries) {
            final existingEntries = await _db.getAllGlossary();
            final exists = existingEntries.any(
              (e) => e.preferredEn == englishOnly.preferredEnglish && e.term.isEmpty,
            );
            
            if (!exists) {
              // Re-add the English-only entry if it was somehow removed
              final glossaryEntry = GlossaryEntry(
                term: '', // Keep empty
                reading: null,
                pos: null,
                preferredEn: englishOnly.preferredEnglish,
                notes: englishOnly.notes ?? 'English-only entry; waiting for Japanese match',
                priority: englishOnly.priority,
                aliases: englishOnly.aliases,
                lastSeenChapter: null,
                isSystem: false,
                updatedAt: DateTime.now(),
              );
              await _db.upsertGlossaryEntry(glossaryEntry);
            }
          }
        } catch (_) {
          // Ignore DB errors in callback
        }
      },
    );

    setState(() {
      translating = false;
      showPauseButton = false;
      progress = 1.0;
      lastTranslatedBook = translatedBook;
      status = 'Done! Title: ${translatedBook.translatedTitle}';
    });

    // Update translated batches display
    final updatedBatches = await _checkTranslatedBatches();
      setState(() {
        translatedBatches.clear();
        translatedBatches.addAll(updatedBatches);
      });

    // Persist translated book metadata for YAML export
    try {
      await _db.setBookMeta(BookMetadata(
        title: translatedBook.translatedTitle,
        author: translatedBook.translatedAuthor,
        overallSummary: translatedBook.overallSummary,
        translatedTitles: finalTranslatedTitles ?? {},
        updatedAt: DateTime.now(),
      ));
      // Recheck translated batches to update metadata batch status
      final updatedBatches = await _checkTranslatedBatches();
      setState(() {
        translatedBatches.clear();
        translatedBatches.addAll(updatedBatches);
      });
    } catch (_) {}

    // Track this book in the glossary repository for future reference
    _glossaryRepo?.addSourceBook(
      glossary_models.BookHistory(
        title: translatedBook.translatedTitle,
        author: translatedBook.translatedAuthor,
        translatedAt: DateTime.now().toIso8601String(),
        chapterCount: translatedBook.chapterCount,
      ),
    );
  }

  void _pauseTranslation() {
    if (_orchestrator?.currentSession != null) {
      _orchestrator!.pauseSession();
      setState(() => status = 'Paused');
    }
  }

  void _resumeTranslation() {
    if (_orchestrator?.currentSession != null) {
      _orchestrator!.resumeSession();
      setState(() => status = 'Resuming...');
    }
  }

  void _cancelTranslation() {
    _orchestrator?.cancelSession();
    setState(() {
      translating = false;
      showPauseButton = false;
      status = 'Translation cancelled';
    });
  }

  void _calculateCost() {
    if (selectedModel == null || epubFile == null || totalChapters == 0) {
      setState(() => costDetails = 'Please select model and EPUB');
      return;
    }

    // Calculate based on actual batch content (fire and forget)
    _calculateCostFromContent();
  }

  Future<void> _calculateCostFromContent() async {
    if (selectedModel == null || translationBatches.isEmpty) return;

    try {
      // Determine which batches to include
      List<TranslationBatch> batchesToCalc;
      if (selectedBatches.isEmpty) {
        batchesToCalc = translationBatches;
      } else {
        batchesToCalc = translationBatches
            .asMap()
            .entries
            .where((e) => selectedBatches.contains(e.key))
            .map((e) => e.value)
            .toList();
      }

      // Calculate total characters from selected batches
      int totalChars = 0;
      for (final batch in batchesToCalc) {
        totalChars += batch.approxContentLength;
      }

      final (cost, tokens) = CostEstimator.estimateCost(
        model: selectedModel!,
        totalChars: totalChars,
        chapterCount: batchesToCalc.length,
        inputTokenPricePerMillion: 0.0, // Not used for token count only
        outputTokenPricePerMillion: 0.0, // Not used for token count only
      );

      setState(() {
        estimatedCost = 0.0; // Not used for token count only
        costDetails = '~${tokens.toStringAsFixed(0)} tokens estimated';
      });
    } catch (e) {
      print('Error calculating cost: $e');
      setState(() => costDetails = 'Error calculating cost');
    }
  }

  Future<void> _updateChapterCount() async {
    if (epubFile == null) return;

    Uint8List epubBytes;
    if (epubFile!.bytes != null) {
      epubBytes = epubFile!.bytes!;
    } else if (epubFile!.path != null) {
      epubBytes = await File(epubFile!.path!).readAsBytes();
    } else {
      return;
    }

    try {
      epubBook = await EpubReader.readBook(epubBytes);
      
      // Build translation batches immediately after importing EPUB
      final pipeline = EpubPipeline(book: epubBook!);
      final batches = await pipeline.buildTranslationBatches();
      
      setState(() {
        totalChapters = epubBook!.Chapters?.length ?? 0;
        translationBatches = batches;
        selectedStartBatch = null;
        selectedEndBatch = null;
        translatedBatches.clear(); // Clear previous translation status
      });
      _calculateCost();
      final updatedBatches = await _checkTranslatedBatches();
      setState(() {
        translatedBatches.clear();
        translatedBatches.addAll(updatedBatches);
      });
    } catch (e) {
      print('Error reading EPUB: $e');
      setState(() => status = 'Error reading EPUB');
    }
  }

  Future<Set<int>> _checkTranslatedBatches() async {
    if (translationBatches.isEmpty) return {};

    try {
      final translatedChapters = await _db.getAllTranslatedChapters();
      final translatedChapterIds = translatedChapters.map((c) => c.chapterId).toSet();
      
      

      final newTranslatedBatches = <int>{};
      
      // Check if metadata is translated
      final meta = await _db.getBookMeta();
      if (meta != null) {
        newTranslatedBatches.add(-1);
        print('DEBUG _checkTranslatedBatches: Metadata batch marked as translated');
      }
      
      // Check content batches
      for (int i = 0; i < translationBatches.length; i++) {
        final batch = translationBatches[i];
        // Check if all pages in this batch are translated
        final allPagesTranslated = batch.pageIds.every((pageId) => translatedChapterIds.contains(pageId));
        if (allPagesTranslated) {
          newTranslatedBatches.add(i);
        } else {
          
          // Debug which pages are missing
          final missingPages = batch.pageIds.where((id) => !translatedChapterIds.contains(id)).toList();
          print('  Missing page IDs: ${missingPages.take(5).join(", ")}');
        }
      }
      
      
      

      return newTranslatedBatches;
    } catch (e) {
      print('Error checking translated batches: $e');
      return {};
    }
  }

  Future<void> _retranslateBatch(int batchIndex) async {
    // Handle metadata batch separately
    if (batchIndex == -1) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Clear Metadata Translation?'),
          content: const Text(
            'This will clear the translated book title, author, and all chapter titles.\n\n'
            'The glossary will be preserved. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clear'),
            ),
          ],
        ),
      );
      
      if (confirmed != true) return;
      
      try {
        setState(() => status = 'Clearing metadata translation...');
        
        // Clear existing metadata
        await _db.clearBookMeta();
        
        // Update translated batches display
        final updatedBatches = await _checkTranslatedBatches();
        setState(() {
          translatedBatches.clear();
          translatedBatches.addAll(updatedBatches);
        });
        
        // Select metadata batch for translation
        setState(() {
          selectedBatches.clear();
          selectedBatches.add(-1);
          status = 'Metadata cleared. Ready to retranslate.';
        });
        
        _calculateCost();
        
        // Show snackbar
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Metadata cleared. Click Translate to retranslate.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      } catch (e) {
        setState(() => status = 'Error clearing metadata: $e');
      }
      return;
    }
    
    if (batchIndex >= translationBatches.length) return;

    final batch = translationBatches[batchIndex];
    
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Batch Translation?'),
        content: Text(
          'This will delete the existing translation and summaries for:\n'
          '${batch.label}\n\n'
          'The glossary will be preserved. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => status = 'Clearing batch ${batchIndex + 1} translations...');

      // Delete translated chapters for all pages in this batch
      final allChapters = await _db.getAllTranslatedChapters();
      for (final chapter in allChapters) {
        if (batch.pageIds.contains(chapter.chapterId)) {
          await _db.deleteTranslatedChapter(chapter.chapterId);
        }
      }

      // Delete chapter summaries for all pages in this batch
      final allSummaries = await _db.getChapterSummaries();
      for (final summary in allSummaries) {
        if (batch.pageIds.contains(summary.chapterId)) {
          await _db.deleteChapterSummary(summary.chapterId);
        }
      }

      // Update translated batches display and select this batch for translation
      final updatedBatches = await _checkTranslatedBatches();
      
      // Update UI state after checking translated batches
      setState(() {
        translatedBatches.clear();
        translatedBatches.addAll(updatedBatches);
        selectedBatches.clear();
        selectedBatches.add(batchIndex);
        status = 'Batch ${batchIndex + 1} cleared. Ready to retranslate.';
      });
      

      _calculateCost();

      // Show snackbar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Batch ${batchIndex + 1} cleared. Click Translate to retranslate.'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() => status = 'Error clearing batch: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _retranslateUntranslated(int batchIndex) async {
    if (batchIndex >= translationBatches.length) return;

    final batch = translationBatches[batchIndex];

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retranslate Untranslated Japanese?'),
        content: Text(
          'This will scan the existing translation for remaining Japanese text and send affected paragraphs for retranslating:\n'
          '${batch.label}\n\n'
          'Only paragraphs with untranslated Japanese will be retranslated. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retranslate'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => status = 'Scanning batch ${batchIndex + 1} for untranslated Japanese...');

      // Get translated chapters for this batch
      final allChapters = await _db.getAllTranslatedChapters();
      final batchChapters = allChapters.where((chapter) => batch.pageIds.contains(chapter.chapterId)).toList();

      if (batchChapters.isEmpty) {
        setState(() => status = 'No translated chapters found for batch ${batchIndex + 1}');
        return;
      }

      // Scan for untranslated Japanese
      final untranslatedParagraphs = <Map<String, dynamic>>[];
      for (final chapter in batchChapters) {
        final spans = TranslationEngine.findJapaneseSpans(chapter.translatedHtml);
        if (spans.isNotEmpty) {
          untranslatedParagraphs.add({
            'chapter': chapter,
            'spans': spans,
          });
        }
      }

      if (untranslatedParagraphs.isEmpty) {
        setState(() => status = 'No untranslated Japanese found in batch ${batchIndex + 1}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No untranslated Japanese found.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      setState(() => status = 'Retranslating ${untranslatedParagraphs.length} paragraphs with untranslated Japanese...');

      // Call orchestrator to retranslate
      await _retranslateParagraphsInline(untranslatedParagraphs);

      setState(() => status = 'Retranslation complete for batch ${batchIndex + 1}');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Retranslated ${untranslatedParagraphs.length} paragraphs.'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() => status = 'Error retranslating batch: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _retranslateParagraphsInline(List<Map<String, dynamic>> untranslatedParagraphs) async {
    // Group paragraphs by chapter
    final chapterGroups = <String, List<Map<String, dynamic>>>{};
    for (final para in untranslatedParagraphs) {
      final chapter = para['chapter'] as TranslatedChapter;
      final spans = para['spans'] as List<Map<String, String>>;
      chapterGroups.putIfAbsent(chapter.chapterId, () => []).add({
        'chapter': chapter,
        'spans': spans,
      });
    }

    // Collect all spans from all chapters for one batch
    final allSpans = <Map<String, dynamic>>[];
    for (final entry in chapterGroups.entries) {
      final chapterId = entry.key;
      final paragraphs = entry.value;
      final chapter = paragraphs.first['chapter'] as TranslatedChapter;

      for (final para in paragraphs) {
        final spans = para['spans'] as List<Map<String, String>>;
        for (final span in spans) {
          allSpans.add({
            'chapterId': chapterId,
            'chapter': chapter,
            'span': span['span']!,
          });
        }
      }
    }

    if (allSpans.isEmpty) {
      setState(() => status = 'Retranslation complete');
      return;
    }

    // One API call for all spans
    final combinedSpans = allSpans.map((s) => s['span'] as String).join('\n\n---\n\n');

    // Get glossary - use existing if available
    final glossary = importedGlossary?.entries ?? <glossary_models.GlossaryEntry>[];

    final systemPrompt = _orchestrator!.translationEngine.buildSystemPrompt(
      glossary: glossary,
      overallSummary: '', // Could load from DB
      priorChapterSummaries: [],
    );

    final userPrompt = '''Translate the following Japanese text snippets to English. These are parts that were not properly translated before.

Respond ONLY with valid JSON. Do not add text, markdown, or explanations.

JSON format:
{
  "translations": [
    {"original": "japanese_text", "translated": "english_text"}
  ]
}

Rules:
- Translate each Japanese snippet to natural English
- Maintain the same meaning and tone
- Respond with the exact JSON format

Japanese text to translate:
$combinedSpans
''';

    setState(() => status = 'Sending all ${allSpans.length} spans for retranslation in one API call...');

    try {
      print('DEBUG: Calling AI for retranslation of all ${allSpans.length} spans');
      final response = useFakeTranslation
          ? _fakeRetranslateParagraphs(allSpans.map((s) => s['span'] as String).toList())
          : await _orchestrator!.aiService.generateCompletion(
              messages: [
                {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': userPrompt},
              ],
              maxTokens: 4096,
              temperature: 0.3,
            );
      print('DEBUG: Got response for all spans');
      setState(() => apiCallCount++);

      print('DEBUG: Retranslation response: $response');

      // Parse response
      final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
      if (jsonMatch != null) {
        final data = jsonDecode(jsonMatch.group(0)!);
        print('DEBUG: Parsed retranslation data: $data');
        if (data['translations'] is List) {
          final translations = data['translations'] as List;

          // Group translations back by chapter
          final chapterUpdates = <String, Map<String, String>>{};
          for (var i = 0; i < translations.length && i < allSpans.length; i++) {
            final translation = translations[i];
            if (translation is Map && translation['original'] != null && translation['translated'] != null) {
              final spanData = allSpans[i];
              final chapterId = spanData['chapterId'] as String;
              final original = translation['original'] as String;
              final translated = translation['translated'] as String;

              chapterUpdates.putIfAbsent(chapterId, () => {});
              chapterUpdates[chapterId]![original] = translated;
            }
          }

          // Update each chapter
          for (final entry in chapterUpdates.entries) {
            final chapterId = entry.key;
            final replacements = entry.value;
            final chapter = chapterGroups[chapterId]!.first['chapter'] as TranslatedChapter;

            var updatedHtml = chapter.translatedHtml;
            for (final replacement in replacements.entries) {
              updatedHtml = updatedHtml.replaceAll(replacement.key, replacement.value);
            }

            print('DEBUG: Updated HTML for chapter $chapterId with ${replacements.length} replacements');

            // Update the chapter in database
            await _db.upsertTranslatedChapter(
              TranslatedChapter(
                chapterId: chapterId,
                chapterIndex: chapter.chapterIndex,
                originalTitle: chapter.originalTitle,
                translatedTitle: chapter.translatedTitle,
                translatedHtml: updatedHtml,
                footnotes: chapter.footnotes,
                imageRefs: chapter.imageRefs,
                pageType: chapter.pageType,
                translatedAt: DateTime.now(),
                sourceHref: chapter.sourceHref,
                originalFilename: chapter.originalFilename,
              ),
            );
          }
        } else {
          print('DEBUG: No translations list in response');
        }
      } else {
        print('DEBUG: No JSON found in retranslation response');
      }
    } catch (e) {
      print('Error retranslating spans: $e');
    }

    setState(() => status = 'Retranslation complete');
  }

  String _fakeRetranslateParagraphs(List<String> spans) {
    final translations = spans.map((span) => {
      'original': span,
      'translated': span.replaceAll(RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]+'), '[TRANSLATED]'),
    }).toList();

    return jsonEncode({'translations': translations});
  }

  Future<void> _retranslateAllUntranslated() async {
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retranslate All Untranslated Japanese?'),
        content: const Text(
          'This will scan all translated batches for remaining Japanese text and send affected paragraphs for retranslating.\n\n'
          'Only paragraphs with untranslated Japanese will be retranslated. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retranslate'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => status = 'Scanning all translated batches for untranslated Japanese...');

      // Get all translated chapters
      final allChapters = await _db.getAllTranslatedChapters();
      final translatedBatchIds = translatedBatches.where((id) => id >= 0).toList(); // Exclude metadata (-1)

      if (translatedBatchIds.isEmpty) {
        setState(() => status = 'No translated batches found');
        return;
      }

      // Collect untranslated paragraphs from all translated batches
      final untranslatedParagraphs = <Map<String, dynamic>>[];
      for (final batchIndex in translatedBatchIds) {
        final batch = translationBatches[batchIndex];
        final batchChapters = allChapters.where((chapter) => batch.pageIds.contains(chapter.chapterId)).toList();

        for (final chapter in batchChapters) {
          final spans = TranslationEngine.findJapaneseSpans(chapter.translatedHtml);
          if (spans.isNotEmpty) {
            untranslatedParagraphs.add({
              'chapter': chapter,
              'spans': spans,
            });
          }
        }
      }

      if (untranslatedParagraphs.isEmpty) {
        setState(() => status = 'No untranslated Japanese found in any translated batch');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No untranslated Japanese found.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      setState(() => status = 'Retranslating ${untranslatedParagraphs.length} paragraphs with untranslated Japanese...');

      // Call retranslation
      await _retranslateParagraphsInline(untranslatedParagraphs);

      setState(() => status = 'Retranslation complete');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Retranslated ${untranslatedParagraphs.length} paragraphs.'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() => status = 'Error retranslating: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportEpub() async {
    if (lastTranslatedBook == null || epubFile == null) {
      setState(() => status = 'No translation available to export');
      return;
    }

    try {
      setState(() => status = 'Preparing EPUB export...');

      // Get all translated content from database (chapters + front matter)
      final allTranslated = await _db.getAllTranslatedChapters();
      print(
          'Found ${allTranslated.length} translated pages in DB (chapters + front matter)');
      
      // Debug: print chapter IDs and types
      for (final chapter in allTranslated) {
        print('  Chapter ID: ${chapter.chapterId}, Type: ${chapter.pageType}, Title: ${chapter.originalTitle}');
      }
      
      if (allTranslated.isEmpty) {
        setState(() => status = 'No translated chapters found in database');
        return;
      }

      // Separate front matter from chapters for proper ordering
      // Note: frontMatter and chapters variables removed as they were unused

      // Always export ALL translated pages regardless of batch selection
      // Selection only affects translation process, not export
      var selectedPages = allTranslated;

      // Avoid duplicate cover: exporter already injects a cover page using the source EPUB cover.
      selectedPages = selectedPages
          .where((c) => c.pageType != 'cover')
          .toList();

      // Preserve order: front matter first (by chapterIndex), then chapters by index
      selectedPages.sort((a, b) {
        if (a.pageType == b.pageType) {
          return a.chapterIndex.compareTo(b.chapterIndex);
        }
        if (a.pageType == 'front' && b.pageType == 'chapter') return -1;
        if (a.pageType == 'chapter' && b.pageType == 'front') return 1;
        return a.pageType.compareTo(b.pageType);
      });

      print('After filtering and sorting, ${selectedPages.length} pages to export:');
      for (final page in selectedPages) {
        print('  Exporting: ${page.chapterId} - ${page.originalTitle}');
      }

      if (selectedPages.isEmpty) {
        setState(() => status = 'No translated pages found');
        return;
      }

      // Group parts by original chapter ID and combine them
      final grouped = <String, List<TranslatedChapter>>{};
      for (final c in selectedPages) {
        final originalId = c.chapterId.replaceAll(RegExp(r'_part_\d+$'), '');
        grouped.putIfAbsent(originalId, () => []).add(c);
      }

      final combinedPages = <TranslatedChapter>[];
      for (final entry in grouped.entries) {
        final parts = entry.value;
        parts.sort((a, b) => a.chapterId.compareTo(b.chapterId)); // sort by part number
        if (parts.length == 1) {
          combinedPages.add(parts[0]);
        } else {
          // Combine parts
          final first = parts[0];
          final bodies = <String>[];
          final combinedImages = <String>[];
          for (final p in parts) {
            // Extract body
            final bodyMatch = RegExp(r'<body[^>]*>([\s\S]*?)</body>', caseSensitive: false).firstMatch(p.translatedHtml);
            if (bodyMatch != null) {
              var body = bodyMatch.group(1)!;
              // Remove injected <h1> if present
              final h1Regex = RegExp(r'^<h1[^>]*>[\s\S]*?</h1>\s*', caseSensitive: false);
              body = body.replaceFirst(h1Regex, '');
              bodies.add(body);
            } else {
              bodies.add(p.translatedHtml); // fallback
            }
            combinedImages.addAll(p.imageRefs);
          }
          var combinedBody = bodies.join('');
          // Inject title (only for chapters, not front matter)
          final finalTitle = first.translatedTitle ?? first.originalTitle;
          if (finalTitle.isNotEmpty && first.pageType == 'chapter') {
            combinedBody = '<h1>${_escape(finalTitle)}</h1>\n' + combinedBody;
          }
          // Wrap with prefix and suffix
          final prefixMatch = RegExp(r'^([\s\S]*?)<body[^>]*>', caseSensitive: false).firstMatch(first.translatedHtml);
          final suffixMatch = RegExp(r'</body>([\s\S]*)$', caseSensitive: false).firstMatch(first.translatedHtml);
          final prefix = prefixMatch?.group(1) ?? '';
          final suffix = suffixMatch?.group(1) ?? '';
          final combinedHtml = '$prefix<body>$combinedBody</body>$suffix';
          combinedPages.add(TranslatedChapter(
            chapterId: entry.key,
            chapterIndex: first.chapterIndex,
            originalTitle: first.originalTitle,
            translatedTitle: first.translatedTitle,
            translatedHtml: combinedHtml,
            footnotes: '{}', // could merge if needed
            imageRefs: combinedImages,
            pageType: first.pageType,
            originalFilename: first.originalFilename,
            translatedAt: DateTime.now(),
          ));
        }
      }

      // Build clean EPUB from scratch (schema + content)
      setState(() => status = 'Generating EPUB file from scratch...');
      final liteChapters = combinedPages
          .map((c) => TranslatedChapterLite(
                title: c.originalTitle.isNotEmpty
                    ? c.originalTitle
                    : (c.pageType == 'chapter'
                        ? 'Chapter ${c.chapterIndex + 1}'
                        : c.originalTitle),
                html:
                    '<!-- TRANSLATED -->\n${EpubPipeline.restoreImages(c.translatedHtml, c.imageRefs, rebaseRelative: true)}',
                originalFilename: c.originalFilename,
              ))
          .toList();

      // Read source EPUB to get images
      Uint8List sourceEpubBytes;
      if (epubFile!.bytes != null) {
        sourceEpubBytes = epubFile!.bytes!;
      } else if (epubFile!.path != null) {
        sourceEpubBytes = await File(epubFile!.path!).readAsBytes();
      } else {
        setState(() => status = 'No EPUB available to extract images');
        return;
      }
      final sourceBook = await EpubReader.readBook(sourceEpubBytes);

      // Attempt to pick a cover image from the source EPUB (prefer filenames containing "cover")
      String? coverImageHref;
      final sourceImages = sourceBook.Content?.Images;
      if (sourceImages != null && sourceImages.isNotEmpty) {
        final coverEntry = sourceImages.entries.firstWhere(
          (e) => e.key.toLowerCase().contains('cover'),
          orElse: () => sourceImages.entries.first,
        );
        coverImageHref = coverEntry.key;
      }

      final epubData = EpubExporter.buildFromScratch(
        title: lastTranslatedBook!.translatedTitle,
        author: lastTranslatedBook!.translatedAuthor,
        language: 'en',
        chapters: liteChapters,
        coverImageHref: coverImageHref,
        sourceBook: sourceBook,
      );
      if (epubData == null) {
        setState(() => status = 'Failed to generate EPUB data');
        return;
      }

      // Save to user-selected location with batch range if applicable
      final chapterSuffix = selectedBatches.isNotEmpty
          ? '_batch${selectedBatches.map((i) => (i + 1).toString()).join("-")}'
          : '';
      final safeTitle = (lastTranslatedBook?.translatedTitle ?? 'book')
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final fileName = '$safeTitle${chapterSuffix}_translated.epub';

      // Use file picker to get save location (don't use bytes parameter)
      setState(() => status = 'Opening file picker...');
      String? result = await FilePicker.platform.saveFile(
        dialogTitle: 'Save translated EPUB',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['epub'],
      );

      // Write the file to the selected location
      if (result != null) {
        // If user removed the extension, add it back
        result = _withExtension(result, '.epub');
        try {
          final parentDir = File(result).parent;
          if (!parentDir.existsSync()) {
            await parentDir.create(recursive: true);
          }
          final file = File(result);
          await file.writeAsBytes(epubData);
        } catch (writeError) {
          setState(() => status = 'Failed to write EPUB file: $writeError');
          return;
        }
      } else {
        // File picker was cancelled, save to current directory as fallback
        setState(() =>
            status = 'File picker cancelled, saving to current directory...');
        try {
          final currentDir = Directory.current.path;
          final fallbackPath = '$currentDir/$fileName';
          final parentDir = File(fallbackPath).parent;
          if (!parentDir.existsSync()) {
            await parentDir.create(recursive: true);
          }
          final file = File(fallbackPath);
          await file.writeAsBytes(epubData);
          result = fallbackPath;
        } catch (fallbackError) {
          setState(() => status = 'Failed to save EPUB file: $fallbackError');
          return;
        }
      }

      setState(() => status =
          'EPUB exported with ${liteChapters.length} translated page(s): $result');
    } catch (e, stackTrace) {
      print('EPUB export error: $e');
      print('Stack trace: $stackTrace');
      setState(() => status = 'EPUB export error: $e');
    }
  }

  Future<void> _exportText() async {
    if (lastTranslatedBook == null) {
      setState(() => status = 'No translation available to export');
      return;
    }

    try {
      setState(() => status = 'Preparing TXT export...');

      final translatedChapters = await _db.getAllTranslatedChapters();
      if (translatedChapters.isEmpty) {
        setState(() => status = 'No translated chapters found in database');
        return;
      }

      // Always export ALL translated pages regardless of batch selection
      // Selection only affects translation process, not export
      var selectedPages = translatedChapters;

      // Avoid duplicate cover in text export as well
      selectedPages = selectedPages
          .where((c) => c.pageType != 'cover')
          .toList();

      // Order front matter first, then chapters
      selectedPages.sort((a, b) {
        if (a.pageType == b.pageType) {
          return a.chapterIndex.compareTo(b.chapterIndex);
        }
        if (a.pageType == 'front' && b.pageType == 'chapter') return -1;
        if (a.pageType == 'chapter' && b.pageType == 'front') return 1;
        return a.pageType.compareTo(b.pageType);
      });

      if (selectedPages.isEmpty) {
        setState(() => status = 'No translated pages found');
        return;
      }

      final filtered = selectedPages
        ..sort((a, b) => a.chapterIndex.compareTo(b.chapterIndex));

      final liteChapters = filtered
          .map((c) => TranslatedChapterLite(
                title: c.originalTitle.isNotEmpty
                    ? c.originalTitle
                    : 'Chapter ${c.chapterIndex + 1}',
                html: c.translatedHtml,
                originalFilename: c.originalFilename,
              ))
          .toList();

      final txtBytes = EpubExporter.buildPlainText(
        title: lastTranslatedBook!.translatedTitle,
        author: lastTranslatedBook!.translatedAuthor,
        chapters: liteChapters,
      );

      final chapterSuffix = selectedBatches.isNotEmpty
          ? '_batch${selectedBatches.map((i) => (i + 1).toString()).join("-")}'
          : '';
      final safeTitle = (lastTranslatedBook?.translatedTitle ?? 'book')
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final fileName = '$safeTitle${chapterSuffix}_translated.txt';

      setState(() => status = 'Opening file picker...');
      String? result = await FilePicker.platform.saveFile(
        dialogTitle: 'Save translated TXT',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['txt'],
      );

      if (result != null) {
        result = _withExtension(result, '.txt');
        try {
          final file = File(result);
          await file.writeAsBytes(txtBytes);
        } catch (writeError) {
          setState(() => status = 'Failed to write TXT file: $writeError');
          return;
        }
      } else {
        setState(() =>
            status = 'File picker cancelled, saving to current directory...');
        try {
          final currentDir = Directory.current.path;
          final fallbackPath = '$currentDir/$fileName';
          final file = File(fallbackPath);
          await file.writeAsBytes(txtBytes);
          result = fallbackPath;
        } catch (fallbackError) {
          setState(() => status = 'Failed to save TXT file: $fallbackError');
          return;
        }
      }

      setState(() => status =
          'TXT exported with ${filtered.length} translated chapter(s): $result');
    } catch (e, stackTrace) {
      print('TXT export error: $e');
      print('Stack trace: $stackTrace');
      setState(() => status = 'TXT export error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 24),
                _buildInputs(),
                const SizedBox(height: 16),
                _buildDropTargets(),
                if (totalChapters > 0) ...[
                  const SizedBox(height: 16),
                  _buildChapterSelection(),
                  const SizedBox(height: 12),
                  _buildCostEstimate(),
                ],
                const SizedBox(height: 24),
                _buildActions(),
                const SizedBox(height: 24),
                _buildProgress(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Icon(Icons.translate, size: 32),
        const SizedBox(width: 12),
        const Expanded(
          child: Text('AI Novel Translator',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        ),
        if (translating) _buildSpinner(),
      ],
    );
  }

  Widget _buildInputs() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          // Narrow layout: stack vertically
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  DropdownButton<AIProvider>(
                    value: provider,
                    onChanged: translating
                        ? null
                        : (p) {
                            if (p != null) {
                              setState(() {
                                provider = p;
                              });
                              _settings.setProvider(p.toString());
                            }
                          },
                    items: AIProvider.values
                        .map((p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.name),
                            ))
                        .toList(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<String>(
                      value: selectedModel,
                      hint: const Text('Model'),
                      isExpanded: true,
                      onChanged: translating
                          ? null
                          : (m) {
                              setState(() => selectedModel = m);
                              if (m != null) {
                                _settings.setSelectedModel(m);
                              }
                            },
                      items: models
                          .map(
                              (m) => DropdownMenuItem(value: m, child: Text(m)))
                          .toList(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                enabled: !translating,
                decoration: const InputDecoration(labelText: 'API Key'),
                onChanged: (v) {
                  apiKey = v;
                  _settings.setApiKey(v);
                },
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: translating ? null : _fetchModels,
                child: const Text('Fetch Models'),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Fake translation (debug)')
                    ,
                subtitle: const Text('Bypass API calls; generate pseudo-English to test flow'),
                value: useFakeTranslation,
                onChanged: translating
                    ? null
                    : (v) {
                        setState(() {
                          useFakeTranslation = v;
                        });
                      },
              ),
            ],
          );
        }
        // Wide layout: single row
        return Row(
          children: [
            DropdownButton<AIProvider>(
              value: provider,
              onChanged: translating
                  ? null
                  : (p) {
                      if (p != null) {
                        setState(() {
                          provider = p;
                        });
                        _settings.setProvider(p.toString());
                      }
                    },
              items: AIProvider.values
                  .map((p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.name),
                      ))
                  .toList(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                enabled: !translating,
                decoration: const InputDecoration(labelText: 'API Key'),
                onChanged: (v) {
                  apiKey = v;
                  _settings.setApiKey(v);
                },
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
                onPressed: translating ? null : _fetchModels,
                child: const Text('Fetch Models')),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: selectedModel,
              hint: const Text('Model'),
              onChanged: translating
                  ? null
                  : (m) {
                      setState(() => selectedModel = m);
                      if (m != null) {
                        _settings.setSelectedModel(m);
                      }
                    },
              items: models
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
            ),
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Fake translation'),
                const SizedBox(width: 8),
                Switch(
                  value: useFakeTranslation,
                  onChanged: translating
                      ? null
                      : (v) {
                          setState(() {
                            useFakeTranslation = v;
                          });
                        },
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildDropTargets() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 500) {
          // Narrow layout: stack vertically
          return Column(
            children: [
              _dropCard('EPUB', epubFile?.name, _pickEpub),
              const SizedBox(height: 16),
              _dropCard('YAML Glossary', yamlFile?.name, _pickYaml),
            ],
          );
        }
        // Wide layout: side by side
        return Row(
          children: [
            Expanded(child: _dropCard('EPUB', epubFile?.name, _pickEpub)),
            const SizedBox(width: 16),
            Expanded(
                child: _dropCard('YAML Glossary', yamlFile?.name, _pickYaml)),
          ],
        );
      },
    );
  }

  Widget _dropCard(String label, String? filename, VoidCallback onTap) {
    return InkWell(
      onTap: translating ? null : onTap,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(12),
          color: Colors.grey.shade100,
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(
                filename ?? 'Drag & drop or click to select',
                style: TextStyle(color: Colors.grey.shade600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportYaml() async {
    // Ensure glossary repository exists even if state was cleared
    _glossaryRepo ??= GlossaryRepository(db: _db, yaml: glossaryYaml);

    // Prefer the last translated book title, but fall back to stored metadata
    String? baseTitle = lastTranslatedBook?.translatedTitle;
    String? baseAuthor = lastTranslatedBook?.translatedAuthor;
    try {
      if (baseTitle == null || baseTitle.isEmpty) {
        final meta = await _db.getBookMeta();
        baseTitle = meta?.title;
        baseAuthor = meta?.author;
      }
    } catch (_) {
      // ignore DB errors for filename fallback
    }

    if (baseTitle == null || baseTitle.isEmpty) {
      setState(() => status = 'No translated book metadata found. Translate a book before exporting YAML.');
      return;
    }

    try {
      final yamlContent = await _glossaryRepo!.exportYaml();

      final safeTitle = baseTitle.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final fileName = '${safeTitle}_glossary.yaml';
      String? result = await FilePicker.platform.saveFile(
        dialogTitle: 'Save glossary YAML',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['yaml','yml'],
      );

      if (result != null) {
        // normalize to .yaml
        result = _withExtension(result, '.yaml');
        try {
          final file = File(result);
          await file.writeAsString(yamlContent, encoding: utf8);
          final exportedName = baseTitle;
          setState(() => status = 'Glossary exported: $exportedName${baseAuthor != null && baseAuthor.isNotEmpty ? ' by $baseAuthor' : ''}');
        } catch (writeError) {
          setState(() => status = 'Failed to write YAML file: $writeError');
        }
      } else {
        setState(() => status = 'Export cancelled');
      }
    } catch (e) {
      setState(() => status = 'YAML export error: $e');
    }
  }

  Widget _buildActions() {
    final canStart = epubFile != null &&
      !translating &&
      (useFakeTranslation || (apiKey.isNotEmpty && selectedModel != null));
    final hasTranslation = lastTranslatedBook != null && !translating;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton(
              onPressed: canStart ? _startTranslation : null,
              child: const Text('Start Translation'),
            ),
            if (epubFile != null && !translating)
              OutlinedButton(
                onPressed: _clearEpub,
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Remove EPUB'),
              ),
            if (showPauseButton && translating) ...[
              ElevatedButton(
                onPressed: _orchestrator?.currentSession?.isPaused ?? false
                    ? _resumeTranslation
                    : _pauseTranslation,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: Text(_orchestrator?.currentSession?.isPaused ?? false
                    ? 'Resume'
                    : 'Pause'),
              ),
              ElevatedButton(
                onPressed: _cancelTranslation,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Cancel'),
              ),
            ],
            if (epubFile != null && !translating) ...[
              ElevatedButton(
                onPressed: () async {
                  // Load all glossary entries from the database
                  List<GlossaryEntry>? existingNames;

                  try {
                    final dbEntries = await _db.getAllGlossary();
                    // Filter out system honorifics, show only user-added entries
                    existingNames =
                        dbEntries.where((e) => !e.isSystem).toList();
                    print(
                        'Loaded ${existingNames.length} entries from database for editing');
                  } catch (e) {
                    print('Error loading glossary entries: $e');
                    existingNames = null;
                  }

                  showDialog<void>(
                    context: context,
                    builder: (BuildContext context) {
                      return KnownNamesDialog(
                        onAddToGlossary: (entries) async {
                          try {
                            // Track which entries changed for find-and-replace
                            final changes = <Map<String, String>>[];

                            // Find entries that were removed (in original but not in new list)
                            // For English-only entries (empty term), match by both term AND preferredEn
                            final removedEntries = <GlossaryEntry>[];
                            if (existingNames != null) {
                              for (final oldEntry in existingNames) {
                                final stillExists = entries.any((e) {
                                  // For entries with term, match by term only
                                  if (e.term.isNotEmpty && oldEntry.term.isNotEmpty) {
                                    return e.term == oldEntry.term;
                                  }
                                  // For English-only entries (empty term), match by both term AND preferredEn
                                  if (e.term.isEmpty && oldEntry.term.isEmpty) {
                                    return e.preferredEn == oldEntry.preferredEn;
                                  }
                                  return false;
                                });
                                if (!stillExists) {
                                  removedEntries.add(oldEntry);
                                }
                              }
                            }

                            // Delete removed entries from database
                            for (final removed in removedEntries) {
                              await _db.deleteGlossaryEntry(removed.term, preferredEn: removed.preferredEn);
                            }

                            for (final entry in entries) {
                              // Get the original entry from database if it exists
                              // For entries with term, match by term; for English-only, match by preferredEn too
                              final oldEntry = existingNames?.firstWhere(
                                (e) {
                                  if (e.term.isNotEmpty && entry.term.isNotEmpty) {
                                    return e.term == entry.term;
                                  }
                                  if (e.term.isEmpty && entry.term.isEmpty) {
                                    return e.preferredEn == entry.preferredEn;
                                  }
                                  return false;
                                },
                                orElse: () => entry,
                              );

                              // Check if the English translation changed
                              // IMPORTANT: Only track changes for entries with Japanese terms (not English-only)
                              // English-only entries should not trigger find-and-replace
                              if (oldEntry != null &&
                                  oldEntry.term.isNotEmpty &&  // Only for Japanese→English entries
                                  oldEntry.preferredEn != entry.preferredEn) {
                                changes.add({
                                  'old': oldEntry.preferredEn,
                                  'new': entry.preferredEn,
                                });
                              }

                              await _db.upsertGlossaryEntry(entry);
                            }

                            // Apply find-and-replace to existing translations if there are changes
                            if (changes.isNotEmpty &&
                                lastTranslatedBook != null) {
                              setState(
                                  () => status = 'Updating translations...');

                              final translatedChapters =
                                  await _db.getAllTranslatedChapters();
                              int replacementCount = 0;

                              for (final chapter in translatedChapters) {
                                String updatedHtml = chapter.translatedHtml;

                                for (final change in changes) {
                                  final oldName = change['old']!;
                                  final newName = change['new']!;

                                  // Replace all occurrences (case-sensitive)
                                  if (updatedHtml.contains(oldName)) {
                                    updatedHtml = updatedHtml.replaceAll(
                                        oldName, newName);
                                    replacementCount++;
                                  }
                                }

                                // Update the chapter if it was modified
                                if (updatedHtml != chapter.translatedHtml) {
                                  await _db.upsertTranslatedChapter(
                                      TranslatedChapter(
                                    chapterId: chapter.chapterId,
                                    chapterIndex: chapter.chapterIndex,
                                    originalTitle: chapter.originalTitle,
                                    translatedTitle: chapter.translatedTitle,
                                    translatedHtml: updatedHtml,
                                    footnotes: chapter.footnotes,
                                    imageRefs: chapter.imageRefs,
                                    pageType: chapter.pageType,
                                    translatedAt: DateTime.now(),
                                    originalFilename: chapter.originalFilename,
                                  ));
                                }
                              }

                              setState(() {
                                status =
                                    'Saved ${entries.length} names, removed ${removedEntries.length}, updated ${changes.length} translations in $replacementCount chapters';
                              });
                            } else {
                              setState(() {
                                final removedMsg = removedEntries.isNotEmpty
                                    ? ', removed ${removedEntries.length}'
                                    : '';
                                status =
                                    'Saved ${entries.length} names$removedMsg to glossary';
                              });
                            }
                          } catch (e) {
                            print('Error saving glossary entries: $e');
                            setState(() => status = 'Error saving names: $e');
                          }
                        },
                        existingNames: existingNames,
                        onRemoveYaml: yamlFile != null
                            ? (BuildContext dialogContext) async {
                                // Show confirmation dialog
                                final result = await showDialog<String>(
                                  context: context,
                                  builder: (BuildContext context) {
                                    return AlertDialog(
                                      title: const Text('Remove YAML Import'),
                                      content: const Text(
                                          'What would you like to do with the imported glossary entries?\n\n'
                                          '• Keep Names: Remove YAML reference but keep all imported names in the database\n'
                                          '• Remove All: Delete YAML reference and all imported glossary entries from the database'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(context)
                                              .pop('cancel'),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).pop('keep'),
                                          child: const Text('Keep Names'),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.of(context)
                                              .pop('remove'),
                                          style: TextButton.styleFrom(
                                              foregroundColor: Colors.red),
                                          child: const Text('Remove All'),
                                        ),
                                      ],
                                    );
                                  },
                                );

                                if (result == 'keep') {
                                  // Close the edit dialog
                                  Navigator.of(dialogContext).pop();

                                  setState(() {
                                    yamlFile = null;
                                    importedGlossary = null;
                                    status =
                                        'YAML reference removed (names kept in database)';
                                  });
                                } else if (result == 'remove') {
                                  try {
                                    // Get all current entries
                                    final allEntries =
                                        await _db.getAllGlossary();

                                    // Delete only non-system entries (imported names)
                                    for (final entry in allEntries) {
                                      if (!entry.isSystem) {
                                        await _db
                                            .deleteGlossaryEntry(entry.term);
                                      }
                                    }

                                    // Close the edit dialog
                                    Navigator.of(dialogContext).pop();

                                    setState(() {
                                      yamlFile = null;
                                      importedGlossary = null;
                                      status =
                                          'YAML and all imported names removed from database';
                                    });
                                  } catch (e) {
                                    print(
                                        'Error removing glossary entries: $e');
                                    setState(() =>
                                        status = 'Error removing entries: $e');
                                  }
                                }
                                // If 'cancel', do nothing and stay in the dialog
                              }
                            : null,
                      );
                    },
                  );
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                child: const Text('Edit Names'),
              ),
            ],
            if (hasTranslation) ...[
              ElevatedButton(
                onPressed: _exportYaml,
                child: const Text('Export YAML'),
              ),
              ElevatedButton(
                onPressed: _exportEpub,
                child: const Text('Export EPUB'),
              ),
              ElevatedButton(
                onPressed: _exportText,
                child: const Text('Export TXT'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(status),
            Text('API calls: $apiCallCount'),
            if (translating && elapsedTime != Duration.zero)
              Text(
                  'Elapsed: ${elapsedTime.inMinutes}m ${elapsedTime.inSeconds % 60}s',
                  style: const TextStyle(fontSize: 12)),
          ],
        ),
      ],
    );
  }

  Widget _buildChapterSelection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Batch Selection (click to include)',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      final updatedBatches = await _checkTranslatedBatches();
                      setState(() {
                        translatedBatches.clear();
                        translatedBatches.addAll(updatedBatches);
                      });
                    },
                    child: const Text('Check Translated'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        selectedBatches.clear();
                      });
                      _calculateCost();
                    },
                    child: const Text('Clear Selection'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: translating ? null : () => _retranslateAllUntranslated(),
                    child: const Text('Retranslate Untranslated'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Debug display
          const SizedBox.shrink(),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: [
              // Metadata batch (always index -1 for selection)
              () {
                final isSelected = selectedBatches.contains(-1);
                final isTranslated = translatedBatches.contains(-1);
                
                return Row(
                  key: ValueKey('metadata_batch'), // Unique key for metadata row
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IgnorePointer(
                      ignoring: isTranslated,
                      child: FilterChip(
                        key: ValueKey('metadata_chip'), // Unique key for metadata chip
                        label: const Text('Metadata\n(Title & Chapter Names)'),
                        selected: isSelected || isTranslated,
                        backgroundColor: isTranslated ? Colors.green[100] : null,
                        selectedColor: isTranslated ? Colors.green[300] : Colors.blueGrey[100],
                        checkmarkColor: isTranslated ? Colors.green[800] : Colors.blueGrey[800],
                        tooltip: isTranslated ? 'Already translated - use refresh to retranslate' : 'Translate book metadata',
                        onSelected: isTranslated ? null : (selected) {
                          setState(() {
                            if (selected) {
                              selectedBatches.add(-1);
                            } else {
                              selectedBatches.remove(-1);
                            }
                          });
                          _calculateCost();
                        },
                      ),
                    ),
                    if (isTranslated) const SizedBox(width: 4),
                    if (isTranslated) IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      tooltip: 'Clear translation',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: translating ? null : () => _retranslateBatch(-1),
                    ),
                  ],
                );
              }(),
              ...List.generate(
                translationBatches.length,
                (i) {
                  final batch = translationBatches[i];
                  final isSelected = selectedBatches.contains(i);
                  final isTranslated = translatedBatches.contains(i);
                return Row(
                  key: ValueKey('batch_$i'), // Unique key for each batch row
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IgnorePointer(
                      ignoring: isTranslated,
                      child: FilterChip(
                        key: ValueKey('chip_$i'), // Unique key for each chip
                        label: Text('${batch.label}\n(${batch.pageCount} pages)'),
                        selected: isSelected || isTranslated,
                        backgroundColor: isTranslated ? Colors.green[100] : null,
                        selectedColor: isTranslated ? Colors.green[300] : Colors.blueGrey[100],
                        checkmarkColor: isTranslated ? Colors.green[800] : Colors.blueGrey[800],
                        tooltip: isTranslated ? 'Already translated - use refresh to retranslate' : null,
                        onSelected: isTranslated ? null : (selected) {
                          setState(() {
                            if (selected) {
                              selectedBatches.add(i);
                            } else {
                              selectedBatches.remove(i);
                            }
                          });
                          _calculateCost();
                        },
                      ),
                    ),
                    if (isTranslated) const SizedBox(width: 4),
                    if (isTranslated) IconButton(
                      icon: const Icon(Icons.refresh, size: 18),
                      tooltip: 'Retranslate untranslated Japanese',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: translating ? null : () => _retranslateUntranslated(i),
                    ),
                    if (isTranslated) const SizedBox(width: 4),
                    if (isTranslated) IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      tooltip: 'Clear translation',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: translating ? null : () => _retranslateBatch(i),
                    ),
                  ],
                );
              },
            )],
          ),
        ],
      ),
    );
  }

  Widget _buildCostEstimate() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.analytics, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child:
                    Text(costDetails.isEmpty ? 'Calculating...' : costDetails),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgress() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(value: translating ? progress : 0),
        const SizedBox(height: 8),
        Text('${(progress * 100).toStringAsFixed(0)}%'),
      ],
    );
  }

  Widget _buildSpinner() {
    return const Row(
      children: [
        SizedBox(
          width: 32,
          height: 32,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(strokeWidth: 3),
              Text('...', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        SizedBox(width: 8),
        Text('Translating...'),
      ],
    );
  }
}

class KnownNamesDialog extends StatefulWidget {
  final Function(List<GlossaryEntry>) onAddToGlossary;
  final List<GlossaryEntry>? existingNames;
  final Function(BuildContext)? onRemoveYaml;

  const KnownNamesDialog({
    super.key,
    required this.onAddToGlossary,
    this.existingNames,
    this.onRemoveYaml,
  });

  @override
  State<KnownNamesDialog> createState() => _KnownNamesDialogState();
}

class _KnownNamesDialogState extends State<KnownNamesDialog> {
  final List<NameEntry> _names = [];
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Load existing names from glossary
    if (widget.existingNames != null) {
      _names.addAll(widget.existingNames!.map((entry) => NameEntry(
            japanese: entry.term.isNotEmpty ? entry.term : null,
            english: entry.preferredEn,
            isEnglishOnly: entry.term.isEmpty,
            originalEntry: entry,
          )));
    }
    // Always start with one empty entry for adding new names
    if (_names.isEmpty) {
      _addNewEntry();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    for (final name in _names) {
      name.dispose();
    }
    super.dispose();
  }

  void _addNewEntry() {
    setState(() {
      _names.add(NameEntry(japanese: '', english: ''));
    });
    // Scroll to bottom after adding
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  void _removeEntry(int index) {
    setState(() {
      _names.removeAt(index);
    });
  }

  void _updateEntry(int index, {String? japanese, String? english}) {
    setState(() {
      if (japanese != null) _names[index].japanese = japanese;
      if (english != null) _names[index].english = english;
    });
  }

  List<GlossaryEntry> _getValidEntries() {
    return _names.where((name) {
      final hasEnglish = name.english.trim().isNotEmpty;
      // Allow saving if there's English text, regardless of Japanese field
      return hasEnglish;
    }).map((name) {
      final hasJapanese = name.japanese?.trim().isNotEmpty ?? false;
      final isEnglishOnly = !hasJapanese;
      if (name.originalEntry != null) {
        // Update existing entry
        return name.originalEntry!.copyWith(
          term: isEnglishOnly ? '' : (name.japanese ?? ''),
          preferredEn: name.english.trim(),
          updatedAt: DateTime.now(),
        );
      } else {
        // Create new entry
        return GlossaryEntry(
          term: isEnglishOnly ? '' : (name.japanese ?? ''),
          preferredEn: name.english.trim(),
          reading: null,
          pos: 'person_name',
          notes:
              isEnglishOnly ? 'English-only suggestion' : 'Manual entry',
          priority: isEnglishOnly ? 75 : 80,
          aliases: [],
          updatedAt: DateTime.now(),
          isSystem: false,
        );
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final validEntries = _getValidEntries();

    return AlertDialog(
      title: Row(
        children: [
          const Text('Edit Names'),
          const Spacer(),
          TextButton.icon(
            onPressed: widget.onRemoveYaml != null
                ? () {
                    widget.onRemoveYaml!(context);
                  }
                : null,
            icon: const Icon(Icons.delete, color: Colors.red),
            label: Text('Remove YAML',
                style: TextStyle(
                    color: widget.onRemoveYaml != null ? Colors.red : Colors.grey)),
          ),
        ],
      ),
      content: SizedBox(
        width: 600,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit character names. Leave Japanese empty for English-only suggestions that will get Japanese names generated when encountered.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _names.length,
                itemBuilder: (context, index) {
                  final name = _names[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: name.japaneseController,
                            onChanged: (value) =>
                                _updateEntry(index, japanese: value),
                            decoration: const InputDecoration(
                              labelText: 'Japanese',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: name.englishController,
                            onChanged: (value) =>
                                _updateEntry(index, english: value),
                            decoration: const InputDecoration(
                              labelText: 'English',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _names.length > 1
                              ? () => _removeEntry(index)
                              : null,
                          icon: const Icon(Icons.delete, color: Colors.red),
                          tooltip: 'Remove this name',
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _addNewEntry,
                  icon: const Icon(Icons.add),
                  label: const Text('Add Name'),
                ),
                const Spacer(),
                Text(
                  '${validEntries.length} valid entries',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: validEntries.isNotEmpty
              ? () {
                  widget.onAddToGlossary(validEntries);
                  Navigator.of(context).pop();
                }
              : null,
          child: Text('Save ${validEntries.length} Names'),
        ),
      ],
    );
  }
}

class NameEntry {
  String? japanese;
  String english;
  bool isEnglishOnly;
  GlossaryEntry? originalEntry;
  late final TextEditingController japaneseController;
  late final TextEditingController englishController;

  NameEntry({
    this.japanese,
    required this.english,
    this.isEnglishOnly = false,
    this.originalEntry,
  }) {
    japaneseController = TextEditingController(text: japanese ?? '');
    englishController = TextEditingController(text: english);
  }

  void dispose() {
    japaneseController.dispose();
    englishController.dispose();
  }
}
