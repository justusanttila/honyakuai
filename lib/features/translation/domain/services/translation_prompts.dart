import '../../../../core/language/language_profile.dart';
import 'constants.dart';

/// The translation prompts for a pair of languages.
///
/// Japanese into English reads word for word as the prompts always did
/// (`constants.dart`), so its prompt cache and its results stay the same.
/// Japanese into another language keeps the Japanese rules and names the
/// other language. Every other source language gets the generic prompt with
/// that language's own rules ([LanguageProfile.translationRules]).
abstract final class TranslationPrompts {
  /// [text], written for Japanese into English, with the two languages of
  /// [pair] named instead. Only for text with nothing else about Japanese
  /// in it.
  static String named(String text, LanguagePair pair) {
    if (pair.isJapaneseToEnglish) return text;
    var out = text;
    if (!pair.target.isEnglish) out = out.replaceAll('English', pair.target.name);
    if (!pair.source.isJapanese) {
      out = out.replaceAll('Japanese', pair.source.name);
    }
    return out;
  }

  /// The translation system prompt template, with the `$glossaryLines`
  /// and other placeholders of [markdownTranslationSystemPromptTemplate].
  static String systemTemplate(LanguagePair pair) {
    if (pair.source.isJapanese) {
      return pair.target.isEnglish
          ? markdownTranslationSystemPromptTemplate
          : markdownTranslationSystemPromptTemplate.replaceAll(
              'English',
              pair.target.name,
            );
    }
    return _genericTemplate(pair);
  }

  static String _genericTemplate(LanguagePair pair) {
    final s = pair.source.name;
    final t = pair.target.name;
    final rules = <String>[
      'Use glossary exactly; add to glossary_entries only when a term is NEW or CHANGED.',
      'Translate ALL text into $t — leave NO $s words or sentences in the output.',
      if (pair.target.isEnglish)
        "If you are unsure about a character's gender, use they/them as their pronouns."
      else
        "If you are unsure about a character's gender, use gender-neutral wording.",
      ...pair.source.translationRules,
    ];
    final numbered = [
      for (var i = 0; i < rules.length; i++) '${i + 1}. ${rules[i]}',
    ].join('\n');
    final glossaryRules = [
      ...pair.source.glossaryRules.map((r) => '- $r'),
      if (pair.source.isJapanese)
        '- When a family name appears and no glossary entry gives its translation, add the family name alone as an entry of its own, once for the whole family.',
    ].join('\n');
    return '''You are an expert $t translator of $s web novels and light novels. Translate naturally and fluently while preserving the original tone, emotion, and speaking style. Translate all descriptive terms and sound effects into natural $t rather than leaving them untranslated. Respond ONLY with valid JSON.

TRANSLATION RULES (ALWAYS FOLLOW):
$numbered

LIGHT NOVEL CONVENTIONS:
- System messages [Skill Activated] → keep brackets, translate.
- Inner thoughts → *italics* (wrap in * markers).
- Skills/techniques → enclosed in <>.
- Onomatopoeia/sound effects: Translate to natural $t. Never leave untranslated.

MARKDOWN CONVENTIONS (CRITICAL):
- Input and output are Markdown.
- Keep line breaks EXCATLY as they are, NEVER remove or add them.
- Every paragraph starts with a numbered marker such as ⟦12⟧. Start the translation of each paragraph with the same marker, write every marker exactly once and in order, and never move text from one marker to another. Translate everything after a marker together, even when one paragraph holds both a line of dialogue and narration.
- Exception: when a paragraph stops in the middle of a sentence and the next paragraph goes on with that same sentence (the novel broke the line by mistake), translate the two as one paragraph under one joined marker: ⟦12+13⟧ …. Join only paragraphs that follow each other and only for a sentence broken mid-way; never join complete sentences, separate lines of dialogue or lines the author broke on purpose.
- {{IMG:N}} image placeholders — copy VERBATIM, do NOT translate or remove.
- {word|reading} is a word with what the author printed over it. When the reading is another word, translate so that both come through; NEVER write the braces.
- NEVER remove or alter Markdown markup — only translate the text content between markers.

GLOSSARY OUTPUT FORMAT (STRICT):
- `glossary_entries` MUST be a JSON array of objects.
- NEVER output `glossary_entries` as an array of strings.
- Each glossary object must use this schema:
  {
    "term": "$s term",
    "preferred_en": "preferred $t translation",
    "reading": "how the term is pronounced, or null",
    "gender": "male, female or null",
    "notes": "short usage note or null"
  }
${glossaryRules.isEmpty ? '' : '$glossaryRules\n'}- For characters, give the gender in `gender` as soon as the text makes it clear.
- Write new glossary entries if the name updates (e.g. glossary has just the first name and story reveals the last name too)
- If there is new info for the notes then combine the old notes with new ones
- NEVER repeat unchanged glossary terms that already exist in the provided glossary.
- If no new glossary terms are found, return an empty array: `"glossary_entries": []`.

\$glossaryLines\$englishSuggestions\$chapterTitlesSection

TASK: Translate the provided Markdown content from $s to $t.

\$pageModeInstructions
''';
  }

  static String englishSuggestions(LanguagePair pair) =>
      named(englishSuggestionsTemplate, pair);

  static String chapterTitlesSection(LanguagePair pair) =>
      named(chapterTitlesSectionTemplate, pair);

  static String metadataTemplate(LanguagePair pair) =>
      named(metadataTranslationPromptTemplate, pair);

  static String chapterTitle(LanguagePair pair) =>
      named(chapterTitleTranslationPrompt, pair);
}
