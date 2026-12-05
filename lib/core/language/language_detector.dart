import 'language_profile.dart';
import 'languages.dart';

/// A guess at the language of some text.
class DetectedLanguage {
  const DetectedLanguage(this.code, {required this.sure});

  final String code;

  /// False when the text gave too little to go on, or two languages fit
  /// about as well: the app then asks.
  final bool sure;

  @override
  String toString() => '$code${sure ? '' : '?'}';
}

/// Works out what language a book is written in from its text, with no
/// model call.
///
/// The script decides most languages on its own: any kana means Japanese,
/// Hangul means Korean, kanji without kana means Chinese, and Thai, Greek,
/// Hebrew and others each have a script of their own. Languages that share
/// a script (most of Europe on Latin, Russian and Ukrainian on Cyrillic)
/// are told apart by their most common words.
abstract final class LanguageDetector {
  /// Letters needed before any guess counts as sure.
  static const minLetters = 40;

  /// Detects the language of [text]. Returns [Languages.unknown], not
  /// sure, when there is nothing to go on.
  static DetectedLanguage detect(String text) {
    final counts = <WritingScript, int>{};
    var kana = 0;
    var letters = 0;
    for (final rune in text.runes) {
      final script = scriptOfLetter(rune);
      if (script == WritingScript.other) continue;
      letters++;
      if (script == WritingScript.japanese) kana++;
      counts[script] = (counts[script] ?? 0) + 1;
    }
    if (letters == 0) {
      return const DetectedLanguage(Languages.unknown, sure: false);
    }
    final enough = letters >= minLetters;

    // Japanese text is full of kana; a Chinese text quoting a Japanese
    // name has a few. Some kana among a lot of kanji is still Japanese.
    final han = counts[WritingScript.han] ?? 0;
    if (kana > 0 && kana >= (kana + han) * 0.1) {
      return DetectedLanguage(Languages.japanese, sure: enough);
    }

    final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    // A novel in Korean or Chinese has English words in it (system
    // messages, brand names); its own script still wins by far.
    final share = top.value / letters;
    switch (top.key) {
      case WritingScript.han:
        return DetectedLanguage(
          _chineseVariant(text),
          sure: enough && share > 0.5,
        );
      case WritingScript.hangul:
        return DetectedLanguage('ko', sure: enough && share > 0.5);
      case WritingScript.japanese:
        return DetectedLanguage(Languages.japanese, sure: enough);
      case WritingScript.greek:
        return DetectedLanguage('el', sure: enough && share > 0.6);
      case WritingScript.hebrew:
        return DetectedLanguage('he', sure: enough && share > 0.6);
      case WritingScript.thai:
        return DetectedLanguage('th', sure: enough && share > 0.6);
      case WritingScript.lao:
        return DetectedLanguage('lo', sure: enough && share > 0.6);
      case WritingScript.khmer:
        return DetectedLanguage('km', sure: enough && share > 0.6);
      case WritingScript.myanmar:
        return DetectedLanguage('my', sure: enough && share > 0.6);
      case WritingScript.bengali:
        return DetectedLanguage('bn', sure: enough && share > 0.6);
      case WritingScript.tamil:
        return DetectedLanguage('ta', sure: enough && share > 0.6);
      case WritingScript.devanagari:
        // Hindi by far most often; Marathi and Nepali share the script.
        return _byWords(text, _devanagariWords, fallback: 'hi', sure: enough);
      case WritingScript.arabic:
        return _byWords(text, _arabicWords, fallback: 'ar', sure: enough);
      case WritingScript.cyrillic:
        return _byWords(text, _cyrillicWords, fallback: 'ru', sure: enough);
      case WritingScript.latin:
        return _byWords(text, _latinWords, sure: enough);
      case WritingScript.other:
        return const DetectedLanguage(Languages.unknown, sure: false);
    }
  }

  /// Simplified or Traditional, from characters that differ between them.
  static String _chineseVariant(String text) {
    var simplified = 0;
    var traditional = 0;
    for (final rune in text.runes) {
      final c = String.fromCharCode(rune);
      if (_simplifiedOnly.contains(c)) simplified++;
      if (_traditionalOnly.contains(c)) traditional++;
    }
    if (traditional > simplified * 2 && traditional >= 3) return 'zh-TW';
    if (simplified > traditional * 2 && simplified >= 3) return 'zh-CN';
    return 'zh';
  }

  static const _simplifiedOnly = '这们说时对会来过还没发现经样国后问门见间长东'
      '车开关马头岁爷书电话气师员实战场无为学听让认从';
  static const _traditionalOnly = '這們說時對會來過還沒發現經樣國後問門見間長東'
      '車開關馬頭歲爺書電話氣師員實戰場無為學聽讓認從';

  /// The language whose common words make up the most of [text]'s words.
  static DetectedLanguage _byWords(
    String text,
    Map<String, Set<String>> words, {
    String? fallback,
    required bool sure,
  }) {
    final tokens = RegExp(r"[\p{L}']+", unicode: true)
        .allMatches(text.toLowerCase())
        .map((m) => m.group(0)!)
        .take(4000)
        .toList();
    if (tokens.isEmpty) {
      return DetectedLanguage(fallback ?? Languages.unknown, sure: false);
    }
    final scores = <String, int>{};
    for (final token in tokens) {
      for (final MapEntry(key: code, value: common) in words.entries) {
        if (common.contains(token)) scores[code] = (scores[code] ?? 0) + 1;
      }
    }
    if (scores.isEmpty) {
      return DetectedLanguage(fallback ?? Languages.unknown, sure: false);
    }
    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final best = ranked.first;
    final second = ranked.length > 1 ? ranked[1].value : 0;
    // Clear when the best language's words are a good part of the text
    // and well ahead of the next one.
    final clear =
        best.value >= tokens.length * 0.12 &&
        best.value >= second * 1.5 &&
        best.value >= 8;
    return DetectedLanguage(best.key, sure: sure && clear);
  }

  static Set<String> _w(String words) => words.split(' ').toSet();

  static final Map<String, Set<String>> _latinWords = {
    'en': _w('the and of to a in is was he she it that his her you i with '
        'for on had as at but not they be have this from were said what'),
    'es': _w('el la de que y en los se del las un por con no una su para es '
        'al lo como más pero sus le ya o este fue ha me sin sobre'),
    'pt': _w('o a de que e do da em um para é com não uma os no se na por '
        'mais as dos como mas foi ao ele das tem à seu sua ou ser quando'),
    'fr': _w('le la de et les des en un une du que est pas il elle je ne '
        'dans qui au sur se ce pour avec son sa mais nous vous était'),
    'de': _w('der die und in den von zu das mit sich des auf für ist im '
        'dem nicht ein eine als auch es an er sie ich war aber wie'),
    'it': _w('il di che e la per un in non è una del le si da con della i '
        'gli lo mi ma come anche al ha era sono questo nel'),
    'nl': _w('de het een en van in is dat op te zijn met voor niet aan er '
        'die maar hij ze ik was ook als dan bij nog om'),
    'pl': _w('i w nie na się z do że to jest jak o co ale po tak za od już '
        'był jego jej mnie go tylko przez może'),
    'id': _w('yang dan di itu dengan untuk tidak ini dari dalam akan pada '
        'juga saya ke karena tersebut bisa ada mereka kamu aku dia sudah'),
    'tr': _w('bir ve bu da de için ile çok ne o ben sen ama gibi daha var '
        'değil olarak kadar en onu bana sonra şey'),
    'vi': _w('và của là có không những một các trong được cho người đã với '
        'này anh tôi cô ta nó thì mà khi lại'),
    'sv': _w('och att det som en på är av för med till den har de inte om '
        'ett jag han hon var men så sig'),
    'da': _w('og at det i en til er som på de med han af for ikke der var '
        'mig sig men et har om vi jeg hun'),
    'nb': _w('og i det som på er en til å han av for med ikke var jeg at '
        'hun seg men har de et om ble'),
    'fi': _w('ja on ei se että hän oli mutta kun niin ole minä sinä hänen '
        'myös tai jo mitä nyt vain'),
    'ro': _w('și în de la cu nu pe se că o un din este mai ce care au fost '
        'el ea dar sunt'),
    'cs': _w('a v se na je že to s z do o jsem ale jak by už tak jeho jen '
        'byl ve není'),
    'hu': _w('a az és hogy nem is egy meg de ez volt csak már mint ki van '
        'még azt el'),
    'fil': _w('ang ng sa na at mga si ay ko ako hindi niya ka kung ito may '
        'naman lang siya'),
    'ms': _w('yang dan di itu dengan untuk tidak ini dari dalam akan pada '
        'juga saya ke kerana boleh ada mereka awak aku dia sudah'),
  };

  static final Map<String, Set<String>> _cyrillicWords = {
    'ru': _w('и в не на я что он с как это она а то по но его к все из у за '
        'так же от мне был было'),
    'uk': _w('і в не на я що він з як це вона а то по але його до все із у '
        'за так же від мені був було її'),
    'bg': _w('и в не на да се че е с за от по като той тя но го ме си беше '
        'са ще'),
    'sr': _w('и у не на да се је са за од по као он она али га ме си био '
        'су ће што'),
  };

  static final Map<String, Set<String>> _arabicWords = {
    'ar': _w('في من على أن إلى هذا التي الذي كان ما لا مع عن هو هي'),
    'fa': _w('و در به از که این را با است آن برای می یک هم تا'),
    'ur': _w('کے میں کی ہے اور سے کو نے کہ یہ پر تھا ہیں'),
  };

  static final Map<String, Set<String>> _devanagariWords = {
    'hi': _w('के है में की और से को का एक यह था पर ने भी'),
    'mr': _w('आणि आहे या की हे ते त्या मी तो होते'),
    'ne': _w('र छ को मा पनि यो त्यो गर्न हो थियो'),
  };
}
