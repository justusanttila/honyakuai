import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/core/language/language_text.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/glossary/domain/services/glossary_names.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';

import '../helpers/texts.dart';

GlossaryEntry _entry(String term, String english) =>
    GlossaryEntry(term: term, preferredEnglish: english);

void main() {
  List<String?> flagged(
    String source,
    String translation,
    List<GlossaryEntry> glossary,
  ) => [
    for (final issue in TranslationChecks.run(
      paired(source, translation).paragraphs,
      glossary: glossary,
    ))
      if (issue.code == 'glossary') issue.quote,
  ];

  final givenOnly = [
    _entry('一ノ瀬・宗一郎', 'Souichirou'),
    _entry('一ノ瀬・千鶴', 'Chizuru'),
    _entry('一ノ瀬・誠司', 'Seiji'),
  ];
  const morning = '一ノ瀬家の朝は早い。';

  test('brackets around a skill in the glossary need not be in the text', () {
    final glossary = [_entry('影歩き', '<Shadow Step>')];
    expect(flagged('影歩きを使った。', 'He used Shadow Step.', glossary), isEmpty);
    expect(flagged('<影歩き>！', '<Shadow Step>!', glossary), isEmpty);
    expect(flagged('影歩きを使った。', 'He used Dark Walk.', glossary), ['影歩き']);
  });

  group('a term', () {
    test('has to be there whole, as words of its own', () {
      final gob = [_entry('ゴブ', 'gob')];
      expect(flagged('ゴブが来た。', 'A goblin came.', gob), ['ゴブ']);
      expect(flagged('ゴブが来た。', 'The gobs came.', gob), isEmpty);
      final stone = [_entry('魔石', 'magic stone')];
      expect(flagged('魔石を拾った。', 'He picked up the magic.', stone), ['魔石']);
      expect(flagged('魔石を拾った。', 'He got Magic Stones.', stone), isEmpty);
    });

    test('may be written the ways its entry allows', () {
      final glossary = [
        _entry('補正', 'bonus/modifier'),
        _entry('器用貧乏', 'Jack of All Trades, Master of None'),
        _entry('武技', 'Martial Arts'),
      ];
      expect(flagged('補正がある。', 'There is a modifier.', glossary), isEmpty);
      expect(
        flagged('器用貧乏だ。', 'He is a jack-of-all-trades.', glossary),
        isEmpty,
      );
      expect(flagged('武技だ。', 'It is a martial art.', glossary), isEmpty);
      expect(flagged('補正がある。', 'There is a change.', glossary), ['補正']);
    });

    test('is the same in full-width letters', () {
      final glossary = [_entry('副委員長Ｂ', 'Vice Rep B')];
      expect(flagged('副委員長Bが来た。', 'Someone came.', glossary), ['副委員長Ｂ']);
      expect(flagged('副委員長Bが来た。', 'Vice Rep B came.', glossary), isEmpty);
    });

    test("isn't meant by the last word of a thing's name", () {
      final glossary = [_entry('デモン・サイズ', 'Demon Scythe')];
      expect(flagged('服のサイズが違う。', 'The size is wrong.', glossary), isEmpty);
      expect(flagged('デモン・サイズだ。', 'It is the size.', glossary), ['デモン・サイズ']);
    });

    test('shared by two katakana names is the word in its place', () {
      final glossary = [
        _entry('メリエール・シム・オムイ', 'Meriel Shim Omui'),
        _entry('メロトーサム・シム・オムイ', 'Melotosam Shim Omui'),
      ];
      expect(flagged('オムイの街だ。', 'It is the town of Omui.', glossary), isEmpty);
      expect(flagged('オムイの街だ。', 'It is the town.', glossary), ['オムイ']);
    });
  });

  group('a family name alone', () {
    test('is no mention of each relative', () {
      expect(
        flagged(
          morning,
          'Mornings at the Ichinose house start early.',
          givenOnly,
        ),
        isEmpty,
      );
      // With one of them in the glossary, too.
      expect(
        flagged(morning, 'The Ichinose house wakes early.', [givenOnly.first]),
        isEmpty,
      );
    });

    test('is checked once against its own entry', () {
      final glossary = [...givenOnly, _entry('一ノ瀬', 'Ichinose')];
      expect(flagged(morning, 'The Ichinose house.', glossary), isEmpty);
      expect(flagged(morning, 'The Ishinose house.', glossary), ['一ノ瀬']);
    });

    test('is checked once against the English the relatives share', () {
      final glossary = [
        _entry('一ノ瀬・宗一郎', 'Souichirou Ichinose'),
        _entry('一ノ瀬・千鶴', 'Chizuru Ichinose'),
      ];
      expect(flagged(morning, 'The Ichinose house.', glossary), isEmpty);
      expect(flagged(morning, 'The Ishinose house.', glossary), ['一ノ瀬']);
    });
  });

  test('a given name or a full name is still checked', () {
    final glossary = [...givenOnly, _entry('一ノ瀬', 'Ichinose')];
    expect(flagged('宗一郎は笑った。', 'He laughed.', glossary), ['一ノ瀬・宗一郎']);
    for (final name in ['一ノ瀬宗一郎', '一ノ瀬・宗一郎']) {
      expect(flagged('$nameは笑った。', 'He laughed.', glossary), [
        '一ノ瀬・宗一郎',
      ], reason: name);
      expect(
        flagged('$nameは笑った。', 'Souichirou laughed.', glossary),
        isEmpty,
        reason: name,
      );
    }
  });

  test('a katakana name has the given name first', () {
    final glossary = [_entry('アリス・リン', 'Alice')];
    expect(flagged('アリスは笑った。', 'She laughed.', glossary), ['アリス・リン']);
    expect(flagged('リンは笑った。', 'Lynn laughed.', glossary), isEmpty);
  });

  group('a name that is an ordinary word too', () {
    test('is not found in a verb', () {
      bool found(String text, String term) =>
          LanguageText.containsTerm(LanguageProfile.japanese, text, term);
      for (final text in ['歩く。', '歩いた。', '歩かない。', '歩けば']) {
        expect(found(text, '歩'), isFalse, reason: text);
      }
      for (final text in ['歩は', '歩が', '歩くん', '歩って', '歩か？', '歩、']) {
        expect(found(text, '歩'), isTrue, reason: text);
      }
    });

    test('is checked only where it is clearly a person', () {
      final glossary = [
        _entry('光', 'Hikaru'),
        _entry('森', 'Mori'),
        _entry('さくら', 'Sakura'),
      ];
      expect(flagged('森に光が差す。', 'Light falls.', glossary), isEmpty);
      expect(flagged('さくらが咲いた。', 'It bloomed.', glossary), isEmpty);
      expect(flagged('光さんが来た。', 'Light came.', glossary), ['光']);
      expect(flagged('さくらちゃんだ。', 'Cherry!', glossary), ['さくら']);
      expect(flagged('大森さんが来た。', 'Oomori came.', glossary), isEmpty);
    });
  });

  group('another form of the word', () {
    test('counts for an ordinary term', () {
      final glossary = [_entry('討伐', 'subjugation')];
      for (final text in [
        'They subjugated the goblins.',
        'Subjugating goblins is hard.',
        'A subjugator came.',
      ]) {
        expect(flagged('討伐した。', text, glossary), isEmpty, reason: text);
      }
      expect(flagged('討伐した。', 'They defeated them.', glossary), ['討伐']);
      expect(flagged('討伐した。', 'The subject left.', glossary), ['討伐']);
      expect(
        flagged('討伐した。', 'They subjugated them.', [
          _entry('討伐', 'Subjugation'),
        ]),
        isEmpty,
      );
    });

    test('does not count for a name', () {
      expect(
        flagged('グレースが来た。', 'She came, gracing us.', [
          GlossaryEntry(
            term: 'グレース',
            preferredEnglish: 'Grace',
            gender: 'female',
          ),
        ]),
        ['グレース'],
      );
      // Not known to be a person, but written as a name in both.
      expect(flagged('マリナが来た。', 'Marine came.', [_entry('マリナ', 'Mariner')]), [
        'マリナ',
      ]);
    });
  });

  group('new entries from the AI', () {
    test('a family name is kept when no full name translates it', () {
      expect(GlossaryNames.isCovered('一ノ瀬', givenOnly), isFalse);
      expect(GlossaryNames.isCovered('宗一郎', givenOnly), isTrue);
      expect(
        GlossaryNames.isCovered('野中', [_entry('野中・柚希', 'Yuzuki Nonaka')]),
        isTrue,
      );
    });

    test('a full name replaces a short one, but not the family\'s', () {
      final family = _entry('一ノ瀬', 'Ichinose');
      expect(GlossaryNames.partialToUpgrade('一ノ瀬・花', [family]), family);
      expect(
        GlossaryNames.partialToUpgrade('一ノ瀬・花', [family, ...givenOnly]),
        isNull,
      );
    });
  });
}
