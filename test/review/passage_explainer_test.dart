import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';

import '../helpers/texts.dart';

void main() {
  final doc = paired(
    '一だ。\n\n魔王が来た。\n\n三だ。\n\n四だ。',
    'One.\n\nThe Demon King came.\n\nThree.\n\nFour.',
    chapterIndex: 2,
  );
  final glossary = [
    GlossaryEntry(term: '魔王', reading: 'maou', preferredEnglish: 'Demon King'),
    GlossaryEntry(term: '勇者', preferredEnglish: 'Hero'),
  ];

  test('takes the selection paragraph with those around it', () {
    final explain = ExplainContext.fromDocument(
      doc,
      first: 2,
      selection: ' Demon\nKing ',
      glossary: glossary,
    )!;
    expect(explain.selection, 'Demon King');
    expect(explain.before.map((p) => p.alias), ['c3.1']);
    expect(explain.target.map((p) => p.alias), ['c3.2']);
    expect(explain.after.map((p) => p.alias), ['c3.3', 'c3.4']);
    expect(explain.glossary.map((e) => e.term), ['魔王']);
    final prompt = explain.prompt();
    expect(prompt, contains('c3.2 *\nJA: 魔王が来た。\nEN: The Demon King came.'));
    expect(prompt, contains('- 魔王 (maou) → Demon King'));
    expect(prompt, isNot(contains('勇者')));
  });

  test('a few paragraphs before and after the selection go along', () {
    final long = paired(
      [for (var i = 1; i <= 12; i++) '文$i。'].join('\n\n'),
      [for (var i = 1; i <= 12; i++) 'Line $i.'].join('\n\n'),
    );
    final explain = ExplainContext.fromDocument(
      long,
      first: 8,
      selection: 'Line',
    )!;
    expect(explain.before.map((p) => p.number), [3, 4, 5, 6, 7]);
    expect(explain.after.map((p) => p.number), [9, 10, 11]);
  });

  test('a question asked aloud takes the whole page along', () {
    final long = paired(
      [for (var i = 1; i <= 20; i++) i == 11 ? '勇者だ。' : '文$i。'].join('\n\n'),
      [for (var i = 1; i <= 20; i++) 'Line $i.'].join('\n\n'),
    );
    final explain = ExplainContext.fromDocument(
      long,
      first: 9,
      selection: 'Line 9.',
      heardOn: (first: 7, last: 12),
      glossary: glossary,
    )!;
    expect(explain.before.map((p) => p.number), [2, 3, 4, 5, 6, 7, 8]);
    // Nothing that wasn't on the page: the reader hasn't heard it yet.
    expect(explain.after.map((p) => p.number), [10, 11, 12]);
    // The names of the whole page, not only of the sentence.
    expect(explain.glossary.map((e) => e.term), ['勇者']);
    final prompt = explain.prompt();
    expect(prompt, contains('The voice was at: "Line 9."'));
    expect(prompt, contains('c1.9 *\nJA: 文9。'));
    expect(prompt, isNot(contains('Selected words')));
    expect(prompt, endsWith('say in a few words how you took it.'));

    const pair = LanguagePair.japaneseToEnglish;
    final typed = PassageExplainer.followUpPromptFor(pair);
    final spoken = PassageExplainer.followUpPromptFor(pair, spoken: true);
    expect(spoken, startsWith(typed));
    expect(spoken, contains('call list_glossary without a query'));
    expect(typed, isNot(contains('was spoken')));
  });

  test('says when the selection is Japanese source text', () {
    final explain = ExplainContext.fromDocument(
      doc,
      first: 2,
      selection: '魔王',
      inSource: true,
    )!;
    expect(explain.inSource, isTrue);
    expect(
      explain.prompt(),
      startsWith('Selected words of the Japanese source: "魔王"'),
    );
    expect(
      ExplainContext.fromDocument(doc, first: 2, selection: 'King')!.prompt(),
      startsWith('Selected words: "King"'),
    );
  });

  test('covers a range, stops at the chapter\'s edges', () {
    final range = ExplainContext.fromDocument(
      doc,
      first: 3,
      last: 4,
      selection: 'Three. Four.',
    )!;
    expect(range.where, 'c3.3–c3.4');
    expect(range.after, isEmpty);

    final first = ExplainContext.fromDocument(doc, first: 1, selection: 'x')!;
    expect(first.before, isEmpty);
    expect(ExplainContext.fromDocument(doc, first: 9, selection: 'x'), isNull);
  });

  test(
    'the original words are taken from the answer only when they are there',
    () {
      final target = paired(
        '「まいったな」と彼は言った。',
        '“I give up,” he said.',
      ).paragraphs;
      String? named(String answer) => sourceWordsNamed(answer, target);
      expect(named('**まいったな** (maitta na) is mild dismay.'), 'まいったな');
      expect(named('**Nuance:** he says **「まいったな」**.'), 'まいったな');
      expect(named('**{彼|かれ}** means he.'), '彼');
      // Misquoted, or not named at all.
      expect(named('**参ったな** is mild dismay.'), isNull);
      expect(named('It is mild dismay.'), isNull);
    },
  );

  test('follow-ups carry earlier answers, the passage only once', () {
    final explain = ExplainContext.fromDocument(
      doc,
      first: 2,
      selection: 'Demon King',
    )!;
    final explainer = PassageExplainer(
      ai: AIService(apiKey: 'x', provider: AIProvider.fakeai, model: 'fake'),
      context: explain,
    );
    final first = ExplainTurn(null)..answer = '魔王 means demon king.';
    final second = ExplainTurn('Why not Maou?');
    // First a footnote, then a talk about the line.
    const ja = LanguagePair.japaneseToEnglish;
    expect(
      explainer.messages([ExplainTurn(null)]).first['content'],
      PassageExplainer.systemPromptFor(ja),
    );
    for (final turns in [
      [first, second],
      [ExplainTurn('Who says this?')],
    ]) {
      expect(
        explainer.messages(turns).first['content'],
        PassageExplainer.conversationPromptFor(ja),
      );
    }
    final messages = explainer.messages([first, second]);
    expect(messages.map((m) => m['role']), [
      'system',
      'user',
      'assistant',
      'user',
    ]);
    expect(messages[1]['content'], contains('Explain the selected words.'));
    expect(messages[2]['content'], '魔王 means demon king.');
    expect(messages[3]['content'], 'Why not Maou?');
  });
}
