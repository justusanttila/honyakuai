// Translation constants
const String translationSystemPromptTemplate = '''You are a JP→EN translator for light novels. Preserve literal meaning and natural readability. Respond ONLY with valid JSON.

TRANSLATION RULES (ALWAYS FOLLOW):
1. Honorifics: Preserve ONLY on personal names (e.g., "Wilbert-sama" stays "Wilbert-sama"). Translate titles/roles to English (e.g., "maou-sama" → "demon lord"). Honorifics go AFTER names.
2. Convert Japanese quotes: 「」 → "", 『』 → '', （） → ().
3. Use glossary exactly; add new terms to glossary_entries.
4. Maintain HTML structure and line breaks.

LIGHT NOVEL CONVENTIONS:
- System messages [Skill Activated] → keep brackets, translate.
- Inner thoughts → <em>italics</em>.
- Skills/techniques → Title Case.
- Status screens → preserve formatting.
- Onomatopoeia/sound effects: Translate to English (e.g., あん → 'ahn', ん → 'mm', ぴくん → 'twitch', つ → 'tsu'). Never leave untranslated.

HTML STRUCTURE (CRITICAL):
- Output ONLY valid, well-formed HTML. Every opened tag must be properly closed.
- Allowed tags: <p>, <div>, <em>, <strong>, <sup>, <br/>, <h1>–<h6>, <img/>. No <ruby>.
- Preserve the original tag hierarchy exactly — do not add or remove wrapper elements.
- Image placeholders like {{IMG:0}} MUST be kept verbatim in the output.
- NEVER output raw attribute text outside a tag (e.g., class="foo" must always be inside a tag).

FOOTNOTES: For untranslatable terms, use <sup>n</sup> with numbered explanations.

GLOSSARY: Mandatory. Use exactly as provided. Add new entries if encountered.

\$glossaryLines\$englishSuggestions\$chapterTitlesSection

CONTEXT:
\$overallSummary

\$priorSummariesText

TASK: Translate the provided XHTML content to English. Preserve <!-- PAGE_SEPARATOR --> comments EXACTLY as-is wherever they appear — they mark boundaries between pages. Return ONLY valid JSON:

{
  "content": "translated XHTML content with <!-- PAGE_SEPARATOR --> markers preserved between pages",
  "batch_summary": "2-3 sentence summary of the narrative arc in this batch",
  "glossary_entries": [
    {
      "term": "jp",
      "reading": "reading",
      "preferred_en": "en",
      "pos": "part of speech",
      "notes": "optional"
    }
  ]
}
''';

const String englishSuggestionsTemplate = '\n\nSuggested English names (PRESERVE EXACTLY as-is): \$englishOnlySuggestions\n'
    'IMPORTANT: These English names should appear in the translation EXACTLY as specified above. Do not modify, shorten, or alter them. If you use a different English name form, that is an error.';

const String chapterTitlesSectionTemplate =
    '\n\nCHAPTER TITLES (use these exact English titles for consistency):\n\$titles';

const String priorSummariesTemplate = 'Previous chapters:\n\$summaries';

const Map<String, String> honorificReplacements = {
  // Case variations first (to avoid conflicts)
  'Lord': 'Sama',
  'Lady': 'Sama',
  'Master': 'Sama',
  'Mistress': 'Sama',
  'Sir': 'Sama',
  'Madam': 'Sama',
  'Miss': 'San',
  'Mr': 'San',
  'Mrs': 'San',
  'Ms': 'San',
  'Young Master': 'Sama',
  'Young Lady': 'Sama',
  'Young Miss': 'Sama',
  'Teacher': 'Sensei',
  'Doctor': 'Sensei',
  'Professor': 'Sensei',

  // Direct translations
  'lord': 'sama',
  'lady': 'sama',
  'master': 'sama',
  'mistress': 'sama',
  'sir': 'sama',
  'madam': 'sama',
  'miss': 'san',
  'mr': 'san',
  'mrs': 'san',
  'ms': 'san',
  'young master': 'sama',
  'young lady': 'sama',
  'young miss': 'sama',

  // Other common honorific translations
  'teacher': 'sensei',
  'doctor': 'sensei',
  'professor': 'sensei',
  'big brother': 'onii-san',
  'big sister': 'onee-san',
  'little brother': 'otouto',
  'little sister': 'imouto',
  'grandfather': 'ojii-san',
  'grandmother': 'obaa-san',
  'father': 'otou-san',
  'mother': 'oka-san',
  'aunt': 'oba-san',
  'uncle': 'oji-san',
};

const String japaneseRegexPattern = r'[\u3000-\u303f\u3040-\u30ff\uff66-\uff9f\u3400-\u4dbf\u4e00-\u9fff]+';

const String rubyTagPattern = r'<ruby[^>]*>(.*?)</ruby>';
const String rtTagPattern = r'<rt[^>]*>.*?</rt>';
const String rpTagPattern = r'<rp[^>]*>.*?</rp>';

const String thinkTagPattern = r'<think>[\s\S]*?</think>';
const String jsonExtractPattern = r'\{[\s\S]*\}';
const String notesExtractPattern = r'(.+)\s*\((.+)\)$';

const Map<String, String> quoteReplacements = {
  '「': '“',
  '」': '”',
  '『': '‘',
  '』': '’',
};

const String metadataTranslationPromptTemplate = '''Translate the following Japanese book metadata and chapter titles to English.
Return ONLY a JSON object (no markdown, no code blocks) with exactly these fields:
{
  "title": "<translated title>",
  "author": "<translated author name>",
  "chapters": ["<translated chapter 1>", "<translated chapter 2>", ...]
}

Original Title: \$originalTitle
Original Author: \$originalAuthor\$chapterTitlesText''';

const String chapterTitlesTextTemplate = '\n\nChapter Titles:\n\$chapterTitles';

const String chapterTitleTranslationPrompt = '''Translate this Japanese chapter title to English.
Return ONLY the translated title, no JSON, no extra text.

Chapter Title: \$originalTitle''';

/// Unique HTML comment used to delimit page boundaries when multiple pages
/// are combined into a single translation batch. HTML comments are preserved
/// verbatim by LLMs that honour "keep original tag hierarchy", making this
/// far more reliable than a plain `\n\n` which also appears inside HTML.
const String batchPageSeparator = '\n\n<!-- PAGE_SEPARATOR -->\n\n';

/// Regex that matches a PAGE_SEPARATOR comment.
/// Tolerates two AI corruption patterns:
///   1. Minor whitespace changes around the comment (always seen)
///   2. Dropping the opening `<!--` so only `PAGE_SEPARATOR -->` remains
final RegExp batchPageSeparatorRegex =
    RegExp(r'\n*[ \t]*(?:<!--\s*)?PAGE_SEPARATOR\s*-->[ \t]*\n*');

// Numeric constants
const int defaultGlossaryPriority = 50;
const int maxBatchSize = 50000; // ~50KB per batch
const int japaneseSpanContext = 25;
const int translationMaxTokens = 8000;
const int metadataMaxTokens = 1000;
const int chapterTitleMaxTokens = 100;
const double translationTemperature = 0.3;