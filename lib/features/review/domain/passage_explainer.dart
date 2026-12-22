import 'package:dio/dio.dart';

import '../../../core/language/language_profile.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import 'batch_document.dart';
import 'translation_checks.dart';

/// What the model sees when asked to explain a few selected words: the
/// paragraphs holding them with one paragraph either side, each with its
/// Japanese source, and the glossary entries that touch them. Nothing of
/// the long translation session goes along, so a question stays small and
/// quick.
class ExplainContext {
  ExplainContext({
    required this.selection,
    required this.before,
    required this.target,
    required this.after,
    this.glossary = const [],
    this.inSource = false,
    this.untranslated = false,
    this.languages = LanguagePair.japaneseToEnglish,
  });

  /// The book is read as is, in its own language: the passage is the
  /// original only, and the reader wants to understand it, not a
  /// translation of it.
  final bool untranslated;

  /// The book's language and the translation's.
  final LanguagePair languages;

  /// The words the reader selected, as shown.
  final String selection;

  /// The selection is Japanese source text, not words of the translation.
  final bool inSource;

  /// The paragraph before the selection's, if there is one in the batch.
  final List<BatchParagraph> before;

  /// The paragraphs the selection covers.
  final List<BatchParagraph> target;

  /// The paragraph after the selection's, if there is one in the batch.
  final List<BatchParagraph> after;

  final List<GlossaryEntry> glossary;

  /// At most this many glossary entries go along.
  static const maxGlossary = 15;

  /// The context for [selection] in the paragraphs [first] to [last] (by
  /// number) of [document]. [englishOverride] replaces the English of a
  /// single target paragraph (text being edited in Review). Null when the
  /// paragraphs are not in the batch.
  static ExplainContext? fromDocument(
    BatchDocument document, {
    required int first,
    int? last,
    required String selection,
    String? englishOverride,
    List<GlossaryEntry> glossary = const [],
    bool inSource = false,
    bool untranslated = false,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final paragraphs = document.paragraphs;
    final end = last ?? first;
    final from = paragraphs.indexWhere((p) => p.number == first);
    final to = paragraphs.lastIndexWhere((p) => p.number == end);
    if (from < 0 || to < from) return null;
    var target = paragraphs.sublist(from, to + 1);
    if (englishOverride != null && target.length == 1) {
      final p = target.single;
      target = [
        BatchParagraph(
          alias: p.alias,
          number: p.number,
          page: p.page,
          source: p.source,
          translation: englishOverride,
          gapBefore: p.gapBefore,
        ),
      ];
    }
    final cleanSelection = selection.replaceAll(RegExp(r'\s+'), ' ').trim();
    return ExplainContext(
      selection: cleanSelection,
      before: from > 0 ? [paragraphs[from - 1]] : const [],
      target: target,
      after: to + 1 < paragraphs.length ? [paragraphs[to + 1]] : const [],
      glossary: glossaryFor(
        target,
        cleanSelection,
        glossary,
        languages: languages,
      ),
      inSource: inSource || untranslated,
      untranslated: untranslated,
      languages: languages,
    );
  }

  /// The entries whose Japanese term is in the target paragraphs' source,
  /// or whose English is in the selection, highest priority first.
  static List<GlossaryEntry> glossaryFor(
    List<BatchParagraph> target,
    String selection,
    List<GlossaryEntry> glossary, {
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final source = target.map((p) => p.source).join('\n');
    final selected = selection.toLowerCase();
    final hits = <GlossaryEntry>[];
    for (final entry in glossary) {
      final terms = [entry.term, ...entry.aliases].where((t) => t.isNotEmpty);
      final english = entry.preferredEnglish.trim().toLowerCase();
      final inSource = terms.any(
        (t) => TranslationChecks.containsTerm(source, t, languages.source),
      );
      final inSelection = english.isNotEmpty && selected.contains(english);
      if (inSource || inSelection) hits.add(entry);
    }
    hits.sort((a, b) => b.priority.compareTo(a.priority));
    return hits.take(maxGlossary).toList();
  }

  /// The aliases of the target paragraphs, as `b3.12` or `b3.12–b3.14`.
  String get where => target.length == 1
      ? target.single.alias
      : '${target.first.alias}–${target.last.alias}';

  /// The first user message: the selection, the passage and the glossary.
  String prompt() {
    if (untranslated) return _untranslatedPrompt();
    final s = languages.source.name;
    final t = languages.target.name;
    final src = languages.source.code.split('-').first.toUpperCase();
    final tgt = languages.target.code.split('-').first.toUpperCase();
    final out = StringBuffer()
      ..writeln(
        inSource
            ? 'Selected words of the $s source: "$selection"'
            : 'Selected words: "$selection"',
      )
      ..writeln('They are in $where.')
      ..writeln()
      ..writeln(
        'The passage, paragraph by paragraph ($s source, then the '
        '$t translation). Paragraphs marked with * hold the selection.',
      );
    void write(BatchParagraph p, {bool selected = false}) {
      out
        ..writeln()
        ..writeln('${p.alias}${selected ? ' *' : ''}')
        ..writeln('$src: ${_oneLine(p.source)}')
        ..writeln('$tgt: ${_oneLine(p.translation ?? '(not translated)')}');
    }

    for (final p in before) {
      write(p);
    }
    for (final p in target) {
      write(p, selected: true);
    }
    for (final p in after) {
      write(p);
    }
    if (glossary.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Glossary entries the translation follows:');
      for (final e in glossary) {
        final reading = (e.reading ?? '').trim();
        final notes = (e.notes ?? '').trim();
        out.writeln(
          '- ${e.term}${reading.isEmpty ? '' : ' ($reading)'} → '
          '${e.preferredEnglish}${notes.isEmpty ? '' : ' — ${_oneLine(notes)}'}',
        );
      }
    }
    return out.toString().trimRight();
  }

  /// [prompt] for a book read as is: the selection and the original
  /// passage, with no translation.
  String _untranslatedPrompt() {
    final s = languages.source.name;
    final out = StringBuffer()
      ..writeln('Selected words: "$selection"')
      ..writeln('They are in $where.')
      ..writeln()
      ..writeln(
        'The passage, paragraph by paragraph, in the original $s. '
        'Paragraphs marked with * hold the selection.',
      );
    void write(BatchParagraph p, {bool selected = false}) {
      out
        ..writeln()
        ..writeln('${p.alias}${selected ? ' *' : ''}')
        ..writeln(_oneLine(p.source));
    }

    for (final p in before) {
      write(p);
    }
    for (final p in target) {
      write(p, selected: true);
    }
    for (final p in after) {
      write(p);
    }
    if (glossary.isNotEmpty) {
      out
        ..writeln()
        ..writeln('Names and terms of this series:');
      for (final e in glossary) {
        final reading = (e.reading ?? '').trim();
        out.writeln(
          '- ${e.term}${reading.isEmpty ? '' : ' ($reading)'} → '
          '${e.preferredEnglish}',
        );
      }
    }
    return out.toString().trimRight();
  }

  static String _oneLine(String text) => text
      .replaceAll(RegExp(r'⟦[^⟧]*⟧'), '')
      .replaceAll(RegExp(r'\s*\n\s*'), ' ')
      .trim();
}

/// One question and the model's answer to it.
class ExplainTurn {
  ExplainTurn(this.question);

  /// Null for the first turn, which asks about the selection itself.
  final String? question;
  String answer = '';
}

/// Asks the model to explain selected words of the translation, then
/// follow-up questions about them, as plain streamed text: no tools, no
/// saved session, just the small [ExplainContext] and the turns so far.
class PassageExplainer {
  PassageExplainer({required this.ai, required this.context});

  final AIService ai;
  final ExplainContext context;

  /// Room for the answer and a thinking model's thinking.
  static const maxTokens = 8000;

  /// The system prompt for a book read as is, in its own language: help
  /// reading the original, for a learner or anyone unsure of a word.
  static String untranslatedPromptFor(LanguagePair pair) {
    final s = pair.source.name;
    final t = pair.target.name;
    final same =
        pair.source.code.split('-').first == pair.target.code.split('-').first;
    final reading = pair.source.isJapanese
        ? ' Give the reading of kanji words in hiragana.'
        : '';
    return 'You help someone reading a novel in the original $s, without a '
        'translation. They selected some words and want to understand '
        'them.\n\n'
        'Answer briefly and concretely${same ? '' : ', in $t'}: what the '
        'words mean here, their nuance in context, and any grammar, set '
        'phrase, slang, wordplay or cultural reference that explains them.'
        '$reading${same ? '' : ' Give a natural $t rendering of the selected words.'} '
        'When they only want the meaning of a word, give it without a '
        'lecture.\n\n'
        'Keep the first answer under about 150 words unless asked for more. '
        'Use Markdown sparingly (bold, short lists). Do not repeat the whole '
        'passage back.';
  }

  /// [systemPrompt] for [pair]: the same advice, naming the languages.
  static String systemPromptFor(LanguagePair pair) {
    if (pair.isJapaneseToEnglish) return systemPrompt;
    var out = systemPrompt
        .replaceAll('English', pair.target.name)
        .replaceAll('Japanese', pair.source.name);
    if (!pair.source.isJapanese) {
      out = out.replaceAll(' (with reading and a literal meaning)', ' (with a literal meaning)');
    }
    return out;
  }

  static const systemPrompt =
      'You help someone reading an English translation of a Japanese novel. '
      'They selected some words of the translation, or of the Japanese '
      'source, and want to understand them: what they mean, or why they '
      'were translated that way. You made this translation yourself, so '
      'speak of its choices as your own, never as some translator\'s (the '
      'reader may have changed lines by hand since).\n\n'
      'Answer briefly and concretely. Point to the Japanese words they '
      'translate (with reading and a literal meaning), or for selected '
      'Japanese, to the English that renders it; explain the meaning '
      'and nuance in context, and say why the English fits or what it '
      'changes or loses. Mention honorifics, set phrases, wordplay, slang '
      'or cultural references when they matter. If the translation looks '
      'wrong, say so plainly and suggest a better wording. When the reader '
      'only wants the meaning of a word, give it without a lecture.\n\n'
      'Keep the first answer under about 150 words unless asked for more. '
      'Use Markdown sparingly (bold, short lists). Do not repeat the whole '
      'passage back.';

  /// The messages for the next answer, given [turns] so far (the last one
  /// is the one being answered).
  List<Map<String, String>> messages(List<ExplainTurn> turns) {
    final out = <Map<String, String>>[
      {
        'role': 'system',
        'content': context.untranslated
            ? untranslatedPromptFor(context.languages)
            : systemPromptFor(context.languages),
      },
    ];
    for (var i = 0; i < turns.length; i++) {
      final turn = turns[i];
      final content = i == 0
          ? turn.question == null
                ? '${context.prompt()}\n\nExplain the selected words.'
                : '${context.prompt()}\n\n${turn.question}'
          : turn.question ?? '';
      out.add({'role': 'user', 'content': content});
      if (i < turns.length - 1) {
        out.add({'role': 'assistant', 'content': turns[i].answer});
      }
    }
    return out;
  }

  /// Streams the answer to the last of [turns].
  Stream<String> answer(
    List<ExplainTurn> turns, {
    CancelToken? cancelToken,
    GenerationProgress? onProgress,
  }) => ai.generateCompletionStream(
    messages: messages(turns),
    maxTokens: maxTokens,
    temperature: 0.3,
    cancelToken: cancelToken,
    onProgress: onProgress,
  );
}
