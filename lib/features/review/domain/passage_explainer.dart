import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../core/language/language_profile.dart';
import '../../../core/language/story_talk.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/models/glossary.dart';
import '../../paragraphs/domain/chapter_text.dart';
import 'added_paragraphs.dart';
import 'selected_place.dart';
import 'translation_checks.dart';
import 'translation_stance.dart';

/// What the model sees when asked to explain a few selected words: the
/// paragraphs holding them with a few before and after, each with its
/// Japanese source, and the glossary entries that touch them. Nothing of
/// the long translation session goes along, so a question stays small and
/// quick.
class ExplainContext {
  ExplainContext({
    required this.selection,
    this.place,
    required this.before,
    required this.target,
    required this.after,
    this.glossary = const [],
    this.inSource = false,
    this.untranslated = false,
    this.languages = LanguagePair.japaneseToEnglish,
    this.spoken = false,
  });

  /// The reader asked aloud while listening: about the page in front of
  /// them, which is the passage here, with the sentence the voice was at in
  /// place of selected words.
  final bool spoken;

  /// The book is read as is, in its own language: the passage is the
  /// original only, and the reader wants to understand it, not a
  /// translation of it.
  final bool untranslated;

  /// The book's language and the translation's.
  final LanguagePair languages;

  /// The words the reader selected, as shown.
  final String selection;

  /// Which of them, when the paragraph has the same words elsewhere too.
  final SelectedPlace? place;

  /// The selection is Japanese source text, not words of the translation.
  final bool inSource;

  /// The paragraphs leading up to the selection's, at most [paragraphsBefore]
  /// and only of its chapter: who speaks or acts is often said only there.
  final List<ChapterParagraph> before;

  /// The paragraphs the selection covers.
  final List<ChapterParagraph> target;

  /// The paragraphs following the selection's, at most [paragraphsAfter] of
  /// its chapter: a line is often given its speaker only after it.
  final List<ChapterParagraph> after;

  final List<GlossaryEntry> glossary;

  static const paragraphsBefore = 5;
  static const paragraphsAfter = 3;

  /// At most this many glossary entries go along.
  static const maxGlossary = 15;

  /// The context for [selection] in the paragraphs [first] to [last] (by
  /// number) of [document]. Null when the
  /// paragraphs are not in the chapter.
  ///
  /// With [heardOn], the first and last paragraph of the page the reader
  /// was listening to, it is for a question they asked aloud: the whole
  /// page goes along, and nothing after it.
  static ExplainContext? fromDocument(
    ChapterText document, {
    required int first,
    int? last,
    required String selection,
    SelectedPlace? place,
    List<GlossaryEntry> glossary = const [],
    bool inSource = false,
    bool untranslated = false,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
    ({int first, int last})? heardOn,
  }) {
    final paragraphs = document.paragraphs;
    final end = last ?? first;
    final from = document.indexOf(first);
    final to = document.indexOf(end);
    if (from < 0 || to < from) return null;
    final target = paragraphs.sublist(from, to + 1);
    final cleanSelection = selection.replaceAll(RegExp(r'\s+'), ' ').trim();
    var start = from;
    var stop = to + paragraphsAfter;
    if (heardOn != null) {
      final top = document.indexOf(heardOn.first);
      if (top >= 0) start = math.min(from, top);
      stop = math.max(to, document.indexOf(heardOn.last));
    }
    start = math.max(0, start - paragraphsBefore);
    stop = math.min(paragraphs.length, stop + 1);
    return ExplainContext(
      selection: cleanSelection,
      place: place,
      before: paragraphs.sublist(start, from),
      target: target,
      after: paragraphs.sublist(to + 1, stop),
      spoken: heardOn != null,
      glossary: glossaryFor(
        heardOn == null ? target : paragraphs.sublist(start, stop),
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
    List<ChapterParagraph> target,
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

  /// The aliases of the target paragraphs, as `c3.12` or `c3.12–c3.14`.
  String get where => target.length == 1
      ? target.single.alias
      : '${target.first.alias}–${target.last.alias}';

  String get _whichWords =>
      'They are in $where.${place == null ? '' : ' ${place!.told}'}';

  /// The first user message: the selection, the passage and the glossary.
  String prompt() {
    if (untranslated) return _untranslatedPrompt();
    final s = languages.source.name;
    final t = languages.target.name;
    final src = languages.source.code.split('-').first.toUpperCase();
    final tgt = languages.target.code.split('-').first.toUpperCase();
    final out = StringBuffer();
    if (spoken) {
      out
        ..writeln(
          'The reader is listening to the book read aloud and stopped to ask '
          'something about the page. The voice was at: "$selection"',
        )
        ..writeln('That is in $where.${place == null ? '' : ' ${place!.told}'}')
        ..writeln(
          'What they ask can be about anything on the page, most likely '
          'something just read.',
        )
        ..writeln()
        ..writeln(
          'The page, with a few paragraphs before it, paragraph by paragraph '
          '($s source, then the $t translation). The voice was in those '
          'marked with *.',
        );
    } else {
      out
        ..writeln(
          inSource
              ? 'Selected words of the $s source: "$selection"'
              : 'Selected words: "$selection"',
        )
        ..writeln(_whichWords)
        ..writeln()
        ..writeln(
          'The passage, paragraph by paragraph ($s source, then the '
          '$t translation). Paragraphs marked with * hold the selection.',
        );
    }
    void write(ChapterParagraph p, {bool selected = false}) {
      out
        ..writeln()
        ..writeln('${p.alias}${selected ? ' *' : ''}')
        ..writeln('$src: ${_oneLine(p.annotatedSource)}')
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
    if (spoken) {
      out
        ..writeln()
        ..writeln(
          'The question was spoken and written down by speech recognition, '
          'so words in it can be misheard, names most of all ("old Marie" for '
          '"Olmari"). Take an odd word as the name or word of the page it sounds '
          'like. If you had to guess what they meant, say in a few words how '
          'you took it.',
        );
    }
    return out.toString().trimRight();
  }

  /// [prompt] for a book read as is: the selection and the original
  /// passage, with no translation.
  String _untranslatedPrompt() {
    final s = languages.source.name;
    final out = StringBuffer()
      ..writeln('Selected words: "$selection"')
      ..writeln(_whichWords)
      ..writeln()
      ..writeln(
        'The passage, paragraph by paragraph, in the original $s. '
        'Paragraphs marked with * hold the selection.',
      );
    void write(ChapterParagraph p, {bool selected = false}) {
      out
        ..writeln()
        ..writeln('${p.alias}${selected ? ' *' : ''}')
        ..writeln(_oneLine(p.annotatedSource));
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

/// The words of the original that [answer] says the selection stands for:
/// the first bold ones that really are in the paragraphs [target]. Null when
/// the model named none, or got them wrong.
String? sourceWordsNamed(String answer, List<ChapterParagraph> target) {
  String bare(String text) => text.replaceAll(RegExp(r'\s+'), '');
  final source = target.map((p) => bare(p.source)).toList();
  for (final match in RegExp(r'\*\*(.+?)\*\*').allMatches(answer)) {
    final words = match
        .group(1)!
        // A reading comes along as it was sent: {漢字|かな}.
        .replaceAllMapped(RegExp(r'\{([^|}]*)\|[^}]*\}'), (m) => m.group(1)!)
        .replaceAll(RegExp('^[\\s「『“"]+|[\\s」』”"]+\$'), '');
    if (words.isEmpty) continue;
    if (source.any((text) => text.contains(bare(words)))) return words;
  }
  return null;
}

/// One question and the model's answer to it.
class ExplainTurn {
  ExplainTurn(this.question);

  /// Null for the first turn, which asks about the selection itself.
  final String? question;
  String answer = '';
}

/// Asks the model for a footnote to selected words of the translation, then
/// follow-up questions about them, as plain streamed text: no tools, no
/// saved session, just the small [ExplainContext] and the turns so far.
/// With a model that can call tools, the follow-ups go to an
/// [EditorChat.aside] that starts from [opening] instead.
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
        '$readerOutsideStoryRule\n\n'
        'Keep the first answer under about 150 words unless asked for more. '
        'Use Markdown sparingly (bold, short lists). Do not repeat the whole '
        'passage back.';
  }

  /// The footnote Explain asks for: what the words mean, why they are
  /// there and what they refer to. The model checks the translation too, but
  /// speaks of it only when something is wrong.
  static String systemPromptFor(LanguagePair pair) => _named(
    'You write footnotes for someone reading a novel translated from '
    'Japanese to English. They selected some words of the translation, or '
    'of the Japanese source, and want the note a good annotated edition '
    'would have there. $translationStance\n\n'
    'First check the selected words against the Japanese, without writing '
    'about it: the meaning, the tone, and who does what to whom, which the '
    'Japanese often leaves out. Explain what the Japanese really says, even '
    'where the translation missed it.\n\n'
    'Then write the note. What they selected tells what they want to '
    'know:\n'
    '- A word or a short phrase: they don\'t know it, or wonder why it was '
    'used here. The first sentence says in plain English what it means, as '
    'to someone who has never met it and without using the same word to '
    'explain it; for a name, who or what that is. Then say why it is used '
    'here: the Japanese it stands for, what the author or the character '
    'does with it, and why the English has this word. When it is part of a '
    'longer phrase, start with the selected part, then the phrase.\n'
    '- A sentence or more: they want to know what it really means. The first '
    'sentence says in other, plain words what is being said, and who does '
    'what to whom where that is easy to miss. Then say what the Japanese '
    'says, literally where that helps, with its nuance and tone, and what '
    'the English changes or loses. Explain single words only where the '
    'meaning hangs on them.\n'
    'When either refers to something (a work, person, place, custom, belief, '
    'piece of history, meme, set phrase or wordplay), say what it is and '
    'what it brings to the scene. Never make a reference up: when there is '
    'none, say nothing of it, and when you are not sure, say so.\n\n'
    '$readerOutsideStoryRule\n\n'
    '$_naming\n\n'
    'Only when the translation is wrong or doubtful, end with one short '
    'paragraph of its own that says so plainly and suggests a better '
    'wording. When it holds, do not mention having checked it.\n\n'
    'Write like a footnote: straight to the point, no greeting and no '
    'headings, usually two to five sentences and under about 120 words. '
    'Leave out what adds nothing. '
    '$_style',
    pair,
  );

  /// The talk after the footnote, or from a question of the reader's own:
  /// about getting the line right. The reader often can't read the original,
  /// so the model has to weigh what they suggest against it.
  static String conversationPromptFor(LanguagePair pair) => _named(
    'You help someone reading a novel translated from Japanese to English. '
    'They stopped at some words to ask about them, and want the line right '
    'before they read on. $translationStance They may not know Japanese.\n\n'
    '- Answer what they ask first, briefly and concretely, from the '
    'Japanese and what happens around it.\n'
    '- The translation can be wrong, and so can a reading they suggest. What '
    'the Japanese says settles it. When it leaves out who acts, speaks or is '
    'spoken to, say who it is, what in the text shows it, and how sure you '
    'are.\n'
    '- When the translation is wrong, give the corrected line.\n\n'
    '$readerOutsideStoryRule\n\n'
    '$_naming\n\n'
    'Keep answers under about 150 words unless asked for more. $_style',
    pair,
  );

  static const _naming =
      'Name the Japanese words you explain (with reading and a literal '
      'meaning). The first time you name the ones selected, or the ones the '
      'selected English stands for, write them in bold: always the Japanese, '
      'never the English, copied exactly as they stand in the source and with '
      'nothing else in the bold. For a sentence, only the words that matter '
      'most.';

  static const _style =
      'Use Markdown sparingly (bold, short lists). Do not repeat the whole '
      'passage back.';

  /// [prompt], written for Japanese to English, with the languages of [pair].
  static String _named(String prompt, LanguagePair pair) {
    if (pair.isJapaneseToEnglish) return prompt;
    final out = prompt
        .replaceAll('English', pair.target.name)
        .replaceAll('Japanese', pair.source.name);
    return pair.source.isJapanese
        ? out
        : out.replaceAll(
            ' (with reading and a literal meaning)',
            ' (with a literal meaning)',
          );
  }

  /// The tools a follow-up has: to read more of the book and to change
  /// what the reader wants changed. Work on whole chapters is for the
  /// Assistant tab.
  static const followUpTools = {
    'read_chapter',
    'read_summaries',
    'search',
    'list_chapters',
    'list_glossary',
    'edit_translation',
    'replace_text',
    'edit_title',
    'shift_translations',
    'join_or_split',
    'update_glossary',
    'retranslate_passages',
  };

  /// The system prompt once the reader writes back and the model gets
  /// [followUpTools]: [conversationPromptFor] with the rules for changes.
  ///
  /// With [spoken] the reader asked aloud, and a name they said may be
  /// spelled like none in the book.
  static String followUpPromptFor(LanguagePair pair, {bool spoken = false}) {
    final target = pair.target.name;
    final source = pair.source.name;
    return '${conversationPromptFor(pair)}\n\n'
        'You have tools:\n'
        '- When the reader asks for a change, or you find together that a '
        'line is wrong, propose the fix with a tool in the same answer, '
        'with a sentence on why, instead of asking whether to. A question '
        'about a line that is right gets an answer in words and no '
        'change.\n'
        '- Paragraphs have names like c12.3 (chapter 12, paragraph 3). Use '
        'read_chapter or search when the answer lies outside the passage you '
        'were given. read_summaries says what happened before this passage: '
        'use it when the passage refers to something earlier, then read the '
        'paragraphs it names.\n'
        '- To change the $target, call edit_translation. `lines` holds one '
        'line for every paragraph from `from` to `to`; for one paragraph '
        'give only `from` and one line. Each line is the whole paragraph as '
        'it will be printed: keep the quotation marks around dialogue, the '
        '*emphasis*, the {{IMG:2}} pictures and everything the reader did '
        'not ask about.\n'
        '- To change only a word or phrase, call replace_text instead of '
        'writing the paragraph again: `where` names the paragraph. Name a '
        'chapter or the book there only when the reader wants it changed '
        'everywhere, and search for it first. It changes every match there: '
        'for one of several same words, use edit_translation.\n'
        '- search looks back from the passage: what comes after it, the '
        'reader has not read, so do not give it away.\n'
        '- When the $target is off by one, each paragraph holding the '
        'translation of the one before or after it, call shift_translations '
        'instead of writing the lines again. It moves everything from `from` '
        'to the end of the chapter, or to `to`, so first find with '
        'read_chapter where it goes wrong and whether it comes right again. '
        'Then call retranslate_passages for the paragraph left empty.\n'
        '- When the $source breaks one sentence over two paragraphs, call '
        'join_or_split to make them one, with the whole sentence translated '
        'anew. It also takes a joined paragraph apart again. To only print a '
        'paragraph as two, put a line break in its line with '
        'edit_translation.\n'
        '- To change the $target title of a chapter or of the book, call '
        'edit_title: titles are not paragraphs, so the other tools leave '
        'them alone. The passage\'s chapter is the number before the dot in '
        'its name; list_chapters shows every title.\n'
        '- To translate a paragraph again from the $source, call '
        'retranslate_passages. To change how a name or term is translated '
        'from now on, call update_glossary; list_glossary shows what it '
        'has.\n'
        '- The reader sees each change as a card to approve or reject, so '
        'do not write the new text out as well. Its result comes once they '
        'have decided and says what became of it, so a change that went '
        'through is no longer up for approval. If one was rejected, do not '
        'repeat it.'
        '${spoken ? _spokenNames : ''}';
  }

  /// The glossary is searched by its letters, which finds nothing for a name
  /// that was misheard.
  static const _spokenNames =
      '\n- The question was spoken. When a name in it is none of those on the '
      'page, call list_glossary without a query to see every name of the '
      'series, and take the one that sounds closest.\n'
      '- The reader is listening, and may not look at the screen. A change to '
      'a sentence or two is read to them, only the sentences that differ, and '
      'they approve or reject it by voice. So change no more than what they '
      'asked about, and say why in one short sentence.';

  /// The messages an [EditorChat] goes on from: the passage, marked so a
  /// stored chat shows only the question, and the [turns] about it.
  List<mpa.ChatMessage> opening(List<ExplainTurn> turns) => [
    for (final (i, turn) in turns.indexed) ...[
      mpa.ChatMessage(
        role: 'user',
        content: i == 0
            ? '${AddedParagraphsBlock.wrap(context.target.map((p) => p.alias), context.prompt())}'
                  '${turn.question ?? 'Explain “${context.selection}”.'}'
            : turn.question ?? '',
      ),
      mpa.ChatMessage(
        role: 'assistant',
        content: turn.answer.trim().isEmpty ? '(No answer.)' : turn.answer,
      ),
    ],
  ];

  /// The messages for the next answer, given [turns] so far (the last one
  /// is the one being answered).
  List<Map<String, String>> messages(List<ExplainTurn> turns) {
    final out = <Map<String, String>>[
      {
        'role': 'system',
        'content': context.untranslated
            ? untranslatedPromptFor(context.languages)
            : turns.length == 1 && turns.single.question == null
            ? systemPromptFor(context.languages)
            : conversationPromptFor(context.languages),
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
