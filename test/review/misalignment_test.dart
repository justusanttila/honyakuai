import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';
import 'package:honyakuai/features/review/domain/misalignment.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/domain/translation_shift.dart';

import '../helpers/scene.dart';
import '../helpers/texts.dart';

void main() {
  /// The scene with the translations that [change] makes of it.
  ChapterText withLines(List<String?> translations) => textOf([
    for (final (i, line) in sceneLines.indexed) (line.$1, translations[i]),
  ]);

  List<String?> right() => [for (final line in sceneLines) line.$2];

  test('a translation that stands right is left alone', () {
    expect(Misalignment.find(textOf(sceneLines).paragraphs), isEmpty);
  });

  test('stays quiet however the right lines are mixed', () {
    for (var seed = 0; seed < 300; seed++) {
      final lines = [...sceneLines]..shuffle(Random(seed));
      expect(
        Misalignment.find(textOf(lines).paragraphs),
        isEmpty,
        reason: 'seed $seed',
      );
    }
  });

  test('finds where a paragraph was skipped', () {
    for (final at in [0, 4, 9, 14]) {
      final lines = right()..removeAt(at);
      // The last paragraph was asked for on its own once it was missing.
      final text = withLines([...lines, sceneLines.last.$2]);
      final found = Misalignment.find(text.paragraphs).single;
      expect(found.down, isTrue);
      expect(found.from, closeTo(at + 1, 1), reason: 'skipped ${at + 1}');
      expect(found.to, isNull);
    }
  });

  test('finds where a paragraph was split in two', () {
    for (final at in [2, 7, 15]) {
      final halves = sceneLines[at].$2!.split(RegExp(r'(?<=[.,]) '));
      final lines = right()
        ..replaceRange(at, at + 1, [halves.first, halves.skip(1).join(' ')]);
      final text = withLines(lines.take(sceneLines.length).toList());
      final found = Misalignment.find(text.paragraphs).single;
      expect(found.down, isFalse);
      expect(found.from, closeTo(at + 2, 1), reason: 'split ${at + 1}');
      expect(found.to, isNull);
    }
  });

  test('the move it suggests puts a skip in the middle right again', () {
    // Paragraph 5 skipped and 21 split: only those in between are off.
    final lines = right()..removeAt(4);
    lines.replaceRange(19, 20, [
      '“...Sorry,',
      'it looks like I dropped my wallet.”',
    ]);
    final text = withLines(lines);
    final found = Misalignment.find(text.paragraphs).single;
    expect(found.down, isTrue);
    expect(found.from, closeTo(5, 1));
    expect(found.to, closeTo(21, 1));
    final moved = shiftTranslations(
      text,
      from: found.from,
      to: found.to,
      down: found.down,
    ).text;
    for (var i = 6; i < 19; i++) {
      expect(moved.paragraphs[i].translation, sceneLines[i].$2);
    }
    expect(Misalignment.find(moved.paragraphs), isEmpty);
  });

  test('glossary names help where there is little else to see', () {
    const names = ['Aoi', 'Kento', 'Marie', 'Sota', 'Hina', 'Goro', 'Yuna'];
    const terms = ['葵', '健人', 'マリエ', '颯太', '陽菜', '五郎', '結奈'];
    final text = textOf([
      for (var i = 0; i < names.length; i++)
        ('${terms[i]}が笑った。', '${names[max(0, i - 1)]} smiled.'),
    ]);
    expect(Misalignment.find(text.paragraphs), isEmpty);
    expect(
      Misalignment.find(
        text.paragraphs,
        glossary: [
          for (var i = 0; i < names.length; i++)
            GlossaryEntry(term: terms[i], preferredEnglish: names[i]),
        ],
      ).single.down,
      isFalse,
    );
  });

  test('the checks note it on the paragraph the move starts from', () {
    final lines = right()..removeAt(4);
    final issue = TranslationChecks.run(
      withLines([...lines, sceneLines.last.$2]).paragraphs,
    ).singleWhere((i) => i.code == misalignedCode);
    expect(ChapterText.parseAlias(issue.alias!)!.number, closeTo(5, 1));
    expect(issue.message, contains('one paragraph'));
  });
}
