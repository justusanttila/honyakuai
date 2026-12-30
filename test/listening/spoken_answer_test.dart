import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/listening/domain/spoken_answer.dart';

void main() {
  test('a word of the original is said by the reading beside it', () {
    for (final (answer, said) in [
      (
        'It stands for **鬱陶しい** (uttōshii, "gloomy") here.',
        'It stands for uttōshii, "gloomy", here.',
      ),
      (
        '**魔王** (maou) literally means demon king.',
        'maou literally means demon king.',
      ),
      (
        'The line has 「鬱陶しい」 (うっとうしい / uttōshii, literally "heavy").',
        'The line has uttōshii, literally "heavy".',
      ),
      ('**魔王**（まおう） means demon king.', 'mao means demon king.'),
      ('The word uttōshii (鬱陶しい) is harsh.', 'The word uttōshii is harsh.'),
      ('The {魔王|まおう} speaks.', 'The mao speaks.'),
      ('He says うざい (annoying) twice.', 'He says uzai, annoying, twice.'),
      ('He says うざい (uzai) twice.', 'He says uzai twice.'),
      ('A pun (from 薔薇, bara) is lost.', 'A pun (from bara) is lost.'),
    ]) {
      expect(spokenAnswer(answer), said, reason: answer);
    }
  });

  test('a word without one is said by the book\'s, or left out', () {
    expect(
      spokenAnswer(
        'Here 俺 is rough, unlike 僕.',
        readings: {'俺': 'おれ', '僕': 'ぼく'},
      ),
      'Here ore is rough, unlike boku.',
    );
    expect(spokenAnswer('**薔薇** means rose.'), 'The Japanese means rose.');
    expect(
      spokenAnswer('It comes from 薔薇.', language: 'Chinese'),
      'It comes from the Chinese.',
    );
    expect(spokenAnswer('**薔薇** (rose) is meant.'), 'rose is meant.');
    expect(
      spokenAnswer('The pronoun 俺 implies pride.'),
      'The pronoun implies pride.',
    );
    expect(spokenAnswer('The hero (勇者) wins.'), 'The hero wins.');
  });

  test('the marks aren\'t read, and paragraphs are named', () {
    expect(
      spokenAnswer(
        '## Note\n\n- **One** thing\n- See [this](https://a.b/c)\n\n---\n'
        '> As in `c12.3` and c1.4–c1.6.',
      ),
      'Note\nOne thing\nSee this\n'
      'As in chapter 12, paragraph 3 and chapter 1, paragraphs 4 to 6.',
    );
  });

  test('kana is written as an English voice can say it', () {
    expect(
      [
        for (final kana in [
          'うっとうしい', 'きょうだい', 'マッチ', 'センパイ', 'ファイター', 'おおきい', //
          'じゅうじゅつ', 'おにいさん', 'がっこう',
        ])
          romajiOf(kana),
      ],
      [
        'uttoshii', 'kyodai', 'matchi', 'senpai', 'faita', 'okii', //
        'jujutsu', 'oniisan', 'gakko',
      ],
    );
  });

  test('the readings printed over words are known', () {
    expect(readingsIn(['{魔王|まおう}と{宿敵|ライバル}']), {'魔王': 'まおう'});
  });
}
