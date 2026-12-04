/// Languages the app knows by name: what books can be written in and what
/// they can be translated into. Any other code still works; it is shown as
/// the code itself.
///
/// Codes are BCP 47 tags as books and EPUB files use them: a bare language
/// (`ja`, `es`) or a language with a script or region where that changes
/// what a reader expects (`zh-CN`, `zh-TW`, `pt-BR`).
abstract final class Languages {
  /// A book whose language could not be worked out yet.
  static const unknown = 'und';

  static const english = 'en';
  static const japanese = 'ja';

  /// Code and English name, in the order pickers list them: the languages
  /// web novels come in most first, then the rest by name.
  static const List<(String, String)> all = [
    ('en', 'English'),
    ('ja', 'Japanese'),
    ('zh', 'Chinese'),
    ('zh-CN', 'Chinese (Simplified)'),
    ('zh-TW', 'Chinese (Traditional)'),
    ('ko', 'Korean'),
    ('af', 'Afrikaans'),
    ('ar', 'Arabic'),
    ('bg', 'Bulgarian'),
    ('bn', 'Bengali'),
    ('ca', 'Catalan'),
    ('cs', 'Czech'),
    ('da', 'Danish'),
    ('de', 'German'),
    ('el', 'Greek'),
    ('es', 'Spanish'),
    ('et', 'Estonian'),
    ('fa', 'Persian'),
    ('fi', 'Finnish'),
    ('fil', 'Filipino'),
    ('fr', 'French'),
    ('he', 'Hebrew'),
    ('hi', 'Hindi'),
    ('hr', 'Croatian'),
    ('hu', 'Hungarian'),
    ('id', 'Indonesian'),
    ('it', 'Italian'),
    ('km', 'Khmer'),
    ('lo', 'Lao'),
    ('lt', 'Lithuanian'),
    ('lv', 'Latvian'),
    ('ms', 'Malay'),
    ('my', 'Burmese'),
    ('nb', 'Norwegian'),
    ('nl', 'Dutch'),
    ('pl', 'Polish'),
    ('pt', 'Portuguese'),
    ('pt-BR', 'Portuguese (Brazil)'),
    ('ro', 'Romanian'),
    ('ru', 'Russian'),
    ('sk', 'Slovak'),
    ('sl', 'Slovenian'),
    ('sr', 'Serbian'),
    ('sv', 'Swedish'),
    ('sw', 'Swahili'),
    ('ta', 'Tamil'),
    ('th', 'Thai'),
    ('tr', 'Turkish'),
    ('uk', 'Ukrainian'),
    ('ur', 'Urdu'),
    ('vi', 'Vietnamese'),
  ];

  static final Map<String, String> _names = {
    for (final (code, name) in all) code.toLowerCase(): name,
  };

  /// [code] in the form [all] spells it: `zh-cn` and `zh_CN` become
  /// `zh-CN`, `jp` (a common slip) becomes `ja`. Empty or null is
  /// [unknown].
  static String normalize(String? code) {
    final raw = (code ?? '').trim().replaceAll('_', '-');
    if (raw.isEmpty) return unknown;
    final lower = raw.toLowerCase();
    if (lower == 'jp' || lower == 'jpn') return japanese;
    if (lower == 'kr' || lower == 'kor') return 'ko';
    if (lower == 'zh-hans' || lower == 'zh-sg') return 'zh-CN';
    if (lower == 'zh-hant' || lower == 'zh-hk' || lower == 'zh-mo') {
      return 'zh-TW';
    }
    if (lower == 'no' || lower == 'nn') return 'nb';
    if (lower == 'tl') return 'fil';
    for (final (known, _) in all) {
      if (known.toLowerCase() == lower) return known;
    }
    // A region the app does not list keeps the bare language.
    final base = lower.split('-').first;
    if (_names.containsKey(base)) return base;
    return lower;
  }

  /// The language's English name, or the code itself when it is not in
  /// [all].
  static String nameOf(String? code) {
    final normalized = normalize(code);
    if (normalized == unknown) return 'Unknown';
    return _names[normalized.toLowerCase()] ?? normalized;
  }

  /// The language without script or region: `zh-TW` is `zh`.
  static String baseOf(String? code) => normalize(code).split('-').first;

  static bool isKnown(String? code) => normalize(code) != unknown;
}
