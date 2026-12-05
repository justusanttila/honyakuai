import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/core/language/language_text.dart';
import 'package:honyakuai/core/language/languages.dart';

void main() {
  final koEn = LanguagePair.of('ko', 'en');
  final esEn = LanguagePair.of('es', 'en');
  final jaZh = LanguagePair.of('ja', 'zh-CN');

  test('languages normalise and name', () {
    expect(Languages.normalize('zh_cn'), 'zh-CN');
    expect(Languages.normalize('JP'), 'ja');
    expect(Languages.normalize('pt-PT'), 'pt');
    expect(Languages.normalize(''), Languages.unknown);
    expect(Languages.nameOf('ko'), 'Korean');
    expect(Languages.nameOf('xx'), 'xx');
  });

  test('profiles: special rules for some languages, generic for the rest', () {
    expect(LanguageProfile.of('ko').translationRules, isNotEmpty);
    expect(LanguageProfile.of('zh-TW').translationRules, isNotEmpty);
    expect(LanguageProfile.of('zh-TW').code, 'zh-TW');
    expect(LanguageProfile.of('zh-TW').name, 'Chinese (Traditional)');
    expect(LanguageProfile.of('es').translationRules, isEmpty);
    expect(LanguageProfile.of('es').script, WritingScript.latin);
    expect(LanguageProfile.of('ru').script, WritingScript.cyrillic);
  });

  test('scripts tell whether leftovers can be found', () {
    expect(LanguagePair.japaneseToEnglish.scriptsDiffer, isTrue);
    expect(koEn.scriptsDiffer, isTrue);
    expect(esEn.scriptsDiffer, isFalse);
    expect(jaZh.scriptsDiffer, isFalse);
    expect(LanguagePair.japaneseToEnglish.lengthRatio, 2.5);
  });

  test('leftover Korean is found as words', () {
    expect(
      LanguageText.leftoverSpans(koEn, 'He said 안녕 하세요 and left.'),
      ['안녕 하세요'],
    );
    expect(LanguageText.leftoverSpans(koEn, 'All English.'), isEmpty);
    expect(LanguageText.leftoverSpans(esEn, 'hola amigo'), isEmpty);
  });

  test('leftover Japanese keeps its old rules', () {
    expect(
      LanguageText.leftoverSpans(
        LanguagePair.japaneseToEnglish,
        'Rin said 「 then リン ran.',
      ),
      ['リン'],
    );
  });

  test('glossary terms as words of their own', () {
    final ko = LanguageProfile.of('ko');
    expect(LanguageText.containsTerm(ko, '김독자는 웃었다.', '김독자'), isTrue);
    expect(LanguageText.containsTerm(ko, '새김독자', '김독자'), isFalse);
    final es = LanguageProfile.of('es');
    expect(LanguageText.containsTerm(es, 'Dijo Ana, y se fue.', 'ana'), isTrue);
    expect(LanguageText.containsTerm(es, 'Mañana llega.', 'ana'), isFalse);
    final zh = LanguageProfile.of('zh');
    expect(LanguageText.containsTerm(zh, '林动睁开双眼', '林动'), isTrue);
    final ja = LanguageProfile.japanese;
    expect(LanguageText.containsTerm(ja, 'リンゴを食べた', 'リン'), isFalse);
    expect(LanguageText.containsTerm(ja, 'リンは笑った', 'リン'), isTrue);
  });
}
