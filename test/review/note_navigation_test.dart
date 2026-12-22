import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/note_navigation.dart';
import 'package:honyakuai/features/review/domain/review_chapter.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

/// Chapter [number] with notes on the paragraphs [noted].
ReviewChapter chapter(int number, int paragraphs, List<int> noted) =>
    ReviewChapter(
      chapterId: number,
      chapterIndex: number - 1,
      title: '',
      paragraphCount: paragraphs,
      translatedCount: paragraphs,
      allIssues: [
        for (final n in noted)
          TranslationIssue(
            code: 'note',
            severity: IssueSeverity.warning,
            message: 'Look at $n',
            alias: 'c$number.$n',
          ),
      ],
    );

void main() {
  test('noted aliases follow the paragraph order', () {
    final b = chapter(1, 5, [4, 2]);
    expect(notedAliases(b), ['c1.2', 'c1.4']);
  });

  test('steps through a chapter, then on to the next chapter with notes', () {
    final chapters = [
      chapter(1, 5, [2, 4]),
      chapter(2, 3, []),
      chapter(3, 4, [3]),
    ];
    expect(nextNote(chapters, 0, null), const NoteStop(0, 'c1.2'));
    expect(nextNote(chapters, 0, 'c1.2'), const NoteStop(0, 'c1.4'));
    expect(nextNote(chapters, 0, 'c1.3'), const NoteStop(0, 'c1.4'));
    expect(nextNote(chapters, 0, 'c1.4'), const NoteStop(2, 'c3.3'));
    expect(nextNote(chapters, 2, 'c3.3'), isNull);
  });

  test('steps backwards into the last note of an earlier chapter', () {
    final chapters = [
      chapter(1, 5, [2, 4]),
      chapter(2, 3, []),
      chapter(3, 4, [3]),
    ];
    expect(
      nextNote(chapters, 2, 'c3.3', forward: false),
      const NoteStop(0, 'c1.4'),
    );
    expect(
      nextNote(chapters, 0, 'c1.4', forward: false),
      const NoteStop(0, 'c1.2'),
    );
    expect(nextNote(chapters, 0, 'c1.2', forward: false), isNull);
    expect(
      nextNote(chapters, 1, null, forward: false),
      const NoteStop(0, 'c1.4'),
    );
  });
}
