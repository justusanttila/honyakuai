import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_detector.dart';

void main() {
  String code(String text) => LanguageDetector.detect(text).code;
  bool sure(String text) => LanguageDetector.detect(text).sure;

  const japanese =
      '俺の名前は東城刃更。どこにでもいる普通の高校生だったはずなのに、ある日'
      '突然、異世界に召喚されてしまった。目の前には見たこともない城が立っていて、'
      '王女様が俺に向かって微笑んでいる。「ようこそ、勇者様」と彼女は言った。';
  const chineseSimplified =
      '林动睁开双眼，望着远处的天空，心中暗暗发誓，这一次他一定要变强。'
      '他们说他是废物，可他从来没有放弃过。师父说过，修炼之路没有捷径，'
      '只有不断地战斗才能突破境界。这一天，他终于来到了宗门的大门前。';
  const chineseTraditional =
      '林動睜開雙眼，望著遠處的天空，心中暗暗發誓，這一次他一定要變強。'
      '他們說他是廢物，可他從來沒有放棄過。師父說過，修煉之路沒有捷徑，'
      '只有不斷地戰鬥才能突破境界。這一天，他終於來到了宗門的大門前。';
  const korean =
      '김독자는 지하철에서 눈을 떴다. 스마트폰 화면에는 낯선 메시지가 떠 있었다. '
      '[메인 시나리오가 시작됩니다.] 그는 이 소설의 결말을 알고 있는 유일한 '
      '독자였다. 유중혁은 아직 이 사실을 모르고 있었다. "형, 괜찮아요?"';

  test('script decides Japanese, Chinese and Korean', () {
    expect(code(japanese), 'ja');
    expect(sure(japanese), isTrue);
    expect(code(chineseSimplified), 'zh-CN');
    expect(code(chineseTraditional), 'zh-TW');
    expect(sure(chineseSimplified), isTrue);
    expect(code(korean), 'ko');
    expect(sure(korean), isTrue);
  });

  test('a Korean novel with English system messages is still Korean', () {
    expect(code('$korean [Status] Level Up! Skill: Fourth Wall'), 'ko');
  });

  test('common words tell languages on the Latin script apart', () {
    expect(
      code(
        'El caballero miró hacia el castillo y pensó en todo lo que había '
        'perdido. No era la primera vez que se enfrentaba a un dragón, pero '
        'sí sería la última. Con la espada en la mano, se acercó a la puerta '
        'del castillo y llamó a sus compañeros para que lo siguieran.',
      ),
      'es',
    );
    expect(
      code(
        'Le chevalier regarda le château et pensa à tout ce qu\'il avait '
        'perdu. Ce n\'était pas la première fois qu\'il affrontait un dragon, '
        'mais ce serait la dernière. Avec son épée dans la main, il '
        's\'approcha de la porte et appela ses compagnons pour qu\'ils le '
        'suivent dans la nuit.',
      ),
      'fr',
    );
    expect(
      code(
        'Der Ritter sah zum Schloss hinauf und dachte an alles, was er '
        'verloren hatte. Es war nicht das erste Mal, dass er gegen einen '
        'Drachen kämpfte, aber es würde das letzte Mal sein. Mit dem Schwert '
        'in der Hand ging er zu der Tür und rief nach seinen Gefährten.',
      ),
      'de',
    );
    expect(
      code(
        'The knight looked up at the castle and thought of everything he had '
        'lost. It was not the first time he had faced a dragon, but it would '
        'be the last. With the sword in his hand, he walked to the gate and '
        'called for his companions to follow him into the night.',
      ),
      'en',
    );
  });

  test('Russian and Ukrainian', () {
    expect(
      code(
        'Рыцарь посмотрел на замок и подумал о том, что он потерял. Это был '
        'не первый раз, когда он сражался с драконом, но он знал, что это '
        'будет последний. С мечом в руке он подошёл к воротам и позвал своих '
        'товарищей, и все они пошли за ним в ночь.',
      ),
      'ru',
    );
    expect(
      code(
        'Лицар подивився на замок і подумав про все, що він втратив. Це був '
        'не перший раз, коли він бився з драконом, але він знав, що це буде '
        'останній. З мечем у руці він підійшов до брами і покликав своїх '
        'товаришів, і всі вони пішли за ним у ніч.',
      ),
      'uk',
    );
  });

  test('too little text is not sure', () {
    expect(sure('はい'), isFalse);
    expect(sure('Hello there'), isFalse);
    expect(code(''), 'und');
    expect(sure('12345 !!!'), isFalse);
  });
}
