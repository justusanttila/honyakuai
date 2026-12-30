import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/daos/paragraphs_dao.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/run/batch_planner.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';

/// The lines of chapter [index], each [length] characters. Row ids are
/// `index * 1000 + line`.
List<PlanLine> chapter(
  int index,
  int count, {
  int length = 100,
  Set<int> translated = const {},
  Set<int> joined = const {},
  Set<int> gaps = const {},
  Set<int> pictures = const {},
}) => [
  for (var i = 0; i < count; i++)
    PlanLine(
      chapterId: index + 1,
      chapterIndex: index,
      id: index * 1000 + i,
      length: length,
      translated: translated.contains(i),
      joined: joined.contains(i),
      gapBefore: gaps.contains(i),
      isPicture: pictures.contains(i),
    ),
];

void main() {
  /// Room for about ten paragraphs of a hundred characters.
  final measure = BatchMeasure(
    maxAnswerTokens: const BatchMeasure(
      maxAnswerTokens: 0,
    ).answerTokens(characters: 1000, paragraphs: 10),
  );
  List<String> labels(List<TranslationBatch> batches) => [
    for (final batch in batches) batch.label,
  ];

  test('short chapters of a book share a batch, as many as fit', () {
    final batches = BatchPlanner(
      measure,
    ).plan([for (var i = 0; i < 5; i++) ...chapter(i, 4)]);
    expect(labels(batches), ['Chapters 1–2', 'Chapters 3–4', 'Chapter 5']);
    expect([for (final b in batches) b.number], [0, 1, 2]);
    expect(batches.first.parts, hasLength(2));
    expect(batches.first.chapterIndices, {0, 1});
  });

  test('a batch counts its paragraphs, joined lines as one and pictures as '
      'none', () {
    final batch = BatchPlanner(
      measure,
    ).plan(chapter(0, 6, joined: {2}, pictures: {4}, translated: {5})).single;
    expect(batch.paragraphs, 3);
    expect(batch.withNumber(7).paragraphs, 3);
    expect(batch.only({0, 3}).paragraphs, 2);
    expect(const TranslationBatch.bookDetails(number: 0).paragraphs, 0);
  });

  test('each chapter of a web novel is a batch of its own', () {
    final batches = BatchPlanner(
      measure,
      oneChapterPerBatch: true,
    ).plan([...chapter(0, 2), ...chapter(1, 2)]);
    expect(labels(batches), ['Chapter 1', 'Chapter 2']);
  });

  test('a long chapter is cut into about equal parts, none too large and '
      'nothing lost', () {
    final batches = BatchPlanner(measure).plan(chapter(4, 25));
    expect(labels(batches), [
      'Chapter 5, part 1 of 3',
      'Chapter 5, part 2 of 3',
      'Chapter 5, part 3 of 3',
    ]);
    final sizes = [for (final b in batches) b.parts.single.rows.length];
    expect(sizes, everyElement(inInclusiveRange(7, 10)));
    expect(
      [for (final b in batches) ...b.parts.single.rows],
      [for (var i = 0; i < 25; i++) 4000 + i],
    );
    for (final batch in batches) {
      expect(batch.answerTokens, lessThanOrEqualTo(measure.maxAnswerTokens));
    }
  });

  test('the cut goes between scenes when a break is near', () {
    final batches = BatchPlanner(measure).plan(chapter(0, 16, gaps: {9}));
    expect(batches.first.parts.single.rows, hasLength(9));
  });

  test('a paragraph longer than a batch goes alone, whole', () {
    final batches = BatchPlanner(
      measure,
    ).plan([...chapter(0, 1, length: 5000)]);
    expect(batches.single.parts.single.rows, {0});
  });

  test('only what is untranslated is taken, unless chosen again', () {
    final lines = [
      ...chapter(0, 3, translated: {0, 1, 2}),
      ...chapter(1, 3, translated: {0}),
    ];
    final batches = BatchPlanner(measure).plan(lines);
    expect(batches.single.parts.single.rows, {1001, 1002});
    expect(batches.single.parts.single.again, isFalse);

    final again = BatchPlanner(measure).plan(lines, chosen: {0}, again: {0});
    expect(again.single.parts.single.rows, {0, 1, 2});
    expect(again.single.parts.single.again, isTrue);
  });

  test('joined lines are one paragraph, and a picture costs nothing', () {
    final batches = BatchPlanner(
      measure,
    ).plan(chapter(0, 3, joined: {1}, pictures: {2}));
    expect(batches.single.parts.single.rows, {0, 2});
    expect(
      batches.single.answerTokens,
      measure.answerTokens(characters: 200, paragraphs: 1),
    );
  });
}
