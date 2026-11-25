import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';

void main() {
  final doc = BatchDocument(
    batchIndex: 3,
    sourcePages: const ['一だ。\n\n魔王が来た。\n\n三だ。\n\n四だ。'],
    translatedPages: const ['One.\n\nThe Demon King came.\n\nThree.\n\nFour.'],
  );
  final glossary = [
    GlossaryEntry(term: '魔王', reading: 'maou', preferredEnglish: 'Demon King'),
    GlossaryEntry(term: '勇者', preferredEnglish: 'Hero'),
  ];

  test('takes the selection paragraph with one either side', () {
    final explain = ExplainContext.fromDocument(
      doc,
      first: 2,
      selection: ' Demon\nKing ',
      glossary: glossary,
    )!;
    expect(explain.selection, 'Demon King');
    expect(explain.before.map((p) => p.alias), ['b3.1']);
    expect(explain.target.map((p) => p.alias), ['b3.2']);
    expect(explain.after.map((p) => p.alias), ['b3.3']);
    expect(explain.glossary.map((e) => e.term), ['魔王']);
    final prompt = explain.prompt();
    expect(prompt, contains('b3.2 *\nJA: 魔王が来た。\nEN: The Demon King came.'));
    expect(prompt, contains('- 魔王 (maou) → Demon King'));
    expect(prompt, isNot(contains('四だ')));
    expect(prompt, isNot(contains('勇者')));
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

  test('covers a range, stops at the batch edges, uses edited English', () {
    final range = ExplainContext.fromDocument(
      doc,
      first: 3,
      last: 4,
      selection: 'Three. Four.',
    )!;
    expect(range.where, 'b3.3–b3.4');
    expect(range.after, isEmpty);

    final edited = ExplainContext.fromDocument(
      doc,
      first: 1,
      selection: 'Uno',
      englishOverride: 'Uno.',
    )!;
    expect(edited.before, isEmpty);
    expect(edited.target.single.translation, 'Uno.');
    expect(ExplainContext.fromDocument(doc, first: 9, selection: 'x'), isNull);
  });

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
