// Translation constants

const String englishSuggestionsTemplate = '\n\nSuggested English names (PRESERVE EXACTLY as-is): \$englishOnlySuggestions\n'
    'IMPORTANT: These English names should appear in the translation EXACTLY as specified above. Do not modify, shorten, or alter them. If you use a different English name form, that is an error.';

const String chapterTitlesSectionTemplate =
    '\n\nCHAPTER TITLES (use these exact English titles for consistency):\n\$titles';

const String japaneseRegexPattern = r'[\u3000-\u303f\u3040-\u30ff\uff66-\uff9f\u3400-\u4dbf\u4e00-\u9fff]+';

const String thinkTagPattern = r'<think>[\s\S]*?</think>';
const String notesExtractPattern = r'(.+)\s*\((.+)\)$';

const Map<String, String> quoteReplacements = {
  '「': '“',
  '」': '”',
  '『': '\u2018',
  '』': '\u2019',
  '（': '(',
  '）': ')',
  '<<': '&lt;',
  '>>': '&gt;',
  '【': '[',
  '】': ']',
  '。': '.',
  'っ': '',
};

const String metadataTranslationPromptTemplate = '''Translate the following Japanese book metadata and chapter titles to English.
Return ONLY a JSON object (no markdown, no code blocks) with exactly these fields:
{
  "title": "<translated title>",
  "author": "<translated author name>",
  "chapters": ["<translated chapter 1>", "<translated chapter 2>", ...]
}

Original Title: \$originalTitle
Original Author: \$originalAuthor\$glossarySectionText\$chapterTitlesText''';

const String chapterTitlesTextTemplate = '\n\nChapter Titles (\$count, numbered; return exactly \$count translated titles in this order, without the numbers):\n\$chapterTitles';

const String metadataGlossarySectionTemplate = '\n\nGLOSSARY (use these name translations exactly):\n\$glossaryLines';

const String chapterTitleTranslationPrompt = '''Translate this Japanese chapter title to English.
Return ONLY the translated title, no JSON, no extra text.

Chapter Title: \$originalTitle''';

/// Brackets are the author's choice: a skill shown as it is used often has
/// them and one mentioned in passing doesn't, so the translation has them
/// only where the original does. Every prompt that writes translated text
/// says so. 《 》 reaches the model as < > already in stored text.
const String bracketsRule =
    'Brackets around skills, techniques and system messages follow the original: '
    'write <...> where it has <>, 〈〉 or 《》, [...] where it has [] or 【】, and add none where it has none. '
    'Capital letters are enough to mark a skill name without brackets ("He used Shadow Step."). '
    'This holds even where the glossary or earlier translated text has brackets the original lacks.';

/// System prompt for the Markdown translation path (non-Grok, default).
///
/// Input is Markdown converted from the source HTML.  The AI returns Markdown
/// that is then converted back to XHTML.  Using Markdown avoids sending raw
/// XHTML to the model, which reduces token count and prevents the model from
/// mangling HTML attributes.  The custom markers below survive the round-trip:
///   ==text==  → sesame-dot emphasis → <span class="em-sesame">text</span>
const String markdownTranslationSystemPromptTemplate = '''You are an expert English translator of Japanese light novels. Translate naturally and fluently while preserving the original tone, emotion, and speaking style. Japanese frequently omits or implies subjects and uses indirect phrasing, especially in emotional or dialogue-heavy scenes. Translate all Japanese descriptive terms and sound effects into natural English rather than leaving them untranslated. Respond ONLY with valid JSON.

TRANSLATION RULES (ALWAYS FOLLOW):
1. Honorifics: Preserve honorifics for names (e.g. Maria-chan, Takumi-kun, onii-san), but do it ONLY on personal names (e.g., "Wilbert-sama" stays "Wilbert-sama"). Translate titles/roles to English (e.g., "maou-sama" → "demon lord"). Honorifics go AFTER names.
2. Convert Japanese quotes: 「」 → "", 『』 → '', （） → ().
3. Use glossary exactly; add to glossary_entries only when a term is NEW or CHANGED.
4. Translate ALL text — leave NO Japanese characters (kanji, hiragana, katakana) in the output.
5. Don't use macrons (such as ō or ū), use normal letters instead (e.g. Toujou instead of Tōjō, or Kajura instead of Kajūra).
6. If you are unsure about characters gender, use they/them as their pronouns.
7. -tachi (たち/達) after a name or pronoun: never write "X and others". Translate it naturally from context: "Kazuto and his friends", "Kazuto's group", "they", or name the people when the scene makes clear who they are. Never guess names that aren't clearly present or meant.

LIGHT NOVEL CONVENTIONS:
- System messages are translated too, e.g. [Skill Activated].
- $bracketsRule
- Inner thoughts → *italics* (wrap in * markers).
- Onomatopoeia/sound effects: Translate to English (e.g., あん → 'ahn', ん → 'mm', ぴくん → 'twitch', つ → 'tsu' or ''). Never leave untranslated.

MARKDOWN CONVENTIONS (CRITICAL):
- Input and output are Markdown.
- Keep line breaks EXCATLY as they are, NEVER remove or add them.
- Every paragraph starts with a numbered marker such as ⟦12⟧. Start the translation of each paragraph with the same marker, write every marker exactly once and in order, and never move text from one marker to another. Translate everything after a marker together, even when one paragraph holds both a line of dialogue and narration.
- Exception: when a paragraph stops in the middle of a sentence and the next paragraph goes on with that same sentence (the novel broke the line by mistake, e.g. ⟦12⟧ …隣の皆女の / ⟦13⟧ 子とは友人みたいだ。), translate the two as one paragraph under one joined marker: ⟦12+13⟧ …. Join only paragraphs that follow each other and only for a sentence broken mid-way; never join complete sentences, separate lines of dialogue or lines the author broke on purpose.
- {{IMG:N}} image placeholders — copy VERBATIM, do NOT translate or remove.
- {漢字|かな} is a word with the reading the author printed over it, given once per chapter for a plain reading. Use it for how names are read. When the reading is another word, such as {宿敵|ライバル}, the characters say the reading and mean the word under it: translate so that both come through. NEVER write the braces or the reading itself.
- NEVER remove or alter Markdown markup — only translate the text content between markers.

GLOSSARY OUTPUT FORMAT (STRICT):
- `glossary_entries` MUST be a JSON array of objects.
- NEVER output `glossary_entries` as an array of strings.
- Each glossary object must use this schema:
  {
    "term": "Japanese term",
    "preferred_en": "preferred English translation",
    "reading": "how the term is read in kana, or null",
    "gender": "male, female or null",
    "notes": "short usage note or null"
  }
- For character names, write the term with ・ separating surname and given name for both kanji and katakana (e.g. "東城・刃更", "バルフレア・ノア").
- When a family name appears and no glossary entry gives its translation, add the family name alone as an entry of its own, once for the whole family (e.g. "一ノ瀬" → "Ichinose").
- For characters, give the gender in `gender` as soon as the text makes it clear, and the reading of the name in `reading`.
- Write new glossary entries if the name updates (e.g. glossary has just the first name and story reveals the last name too)
- If there is new info for the notes then combine the old notes with new ones
- NEVER repeat unchanged glossary terms that already exist in the provided glossary.
- If no new glossary terms are found, return an empty array: `"glossary_entries": []`.

\$glossaryLines\$englishSuggestions\$chapterTitlesSection

TASK: Translate the provided Markdown content from Japanese to English.

\$pageModeInstructions
''';

/// How a request sent on its own holds its text and wants its answer.
const String requestFormatInstructions =
  'Input is {"pages": {"p0": "...", "p1": "...", ...}} — respond with:\n'
  '{"pages": {"p0": "translated p0", "p1": "translated p1", ...}, "glossary_entries": [{"term":"...","preferred_en":"...","reading":null,"gender":null,"notes":null}]}';

/// What comes before the already translated text around a request that
/// fills a hole.
const String surroundingsHeader =
    'The text around it, already translated (context only; do not translate '
    'it again):';

// Numeric constants
const int defaultGlossaryPriority = 50;
const int japaneseSpanContext = 25;
/// How many more times the paragraphs that did not come back well are asked
/// for.
const int translationMaxRetries = 2;
/// Short answers, with room for thinking models to think first. One
/// request holds at most [metadataTitlesPerRequest] chapter titles, about
/// 3k tokens of answer.
const int metadataMaxTokens = 16000;
/// Chapter titles per metadata request. A long web novel has a thousand
/// chapters, far more than one answer can hold.
const int metadataTitlesPerRequest = 100;
const double translationTemperature = 0.3;
