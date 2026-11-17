import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart' as db;
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/note_navigation.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

ReviewBatch batch(int index, int paragraphs, List<int> noted) {
  final source = [List.generate(paragraphs, (i) => '文$i。').join('\n')];
  final translated = [List.generate(paragraphs, (i) => 'Line $i.').join('\n')];
  final issues = [
    for (final n in noted)
      TranslationIssue(
        code: 'note',
        severity: IssueSeverity.warning,
        message: 'Look at $n',
        alias: 'b$index.$n',
      ),
  ];
  return ReviewBatch(
    db.TranslationBatch(
      id: index,
      bookId: 'book',
      batchIndex: index,
      batchType: 'content',
      originalText: '',
      translatedText: '',
      isTranslated: true,
      isExported: false,
      summary: '',
      chapterTitles: '[]',
      sourceMarkdown: BatchDocument.encodePages(source),
      translatedMarkdown: BatchDocument.encodePages(translated),
      reviewStatus: 'ok',
      issues: TranslationIssue.encodeList(issues),
      revision: 0,
    ),
  );
}

void main() {
  test('noted aliases follow the paragraph order', () {
    final b = batch(1, 5, [4, 2]);
    expect(notedAliases(b), ['b1.2', 'b1.4']);
  });

  test('steps through a batch, then on to the next batch with notes', () {
    final batches = [
      batch(1, 5, [2, 4]),
      batch(2, 3, []),
      batch(3, 4, [3]),
    ];
    expect(nextNote(batches, 1, null), const NoteStop(1, 'b1.2'));
    expect(nextNote(batches, 1, 'b1.2'), const NoteStop(1, 'b1.4'));
    expect(nextNote(batches, 1, 'b1.3'), const NoteStop(1, 'b1.4'));
    expect(nextNote(batches, 1, 'b1.4'), const NoteStop(3, 'b3.3'));
    expect(nextNote(batches, 3, 'b3.3'), isNull);
  });

  test('steps backwards into the last note of an earlier batch', () {
    final batches = [
      batch(1, 5, [2, 4]),
      batch(2, 3, []),
      batch(3, 4, [3]),
    ];
    expect(
      nextNote(batches, 3, 'b3.3', forward: false),
      const NoteStop(1, 'b1.4'),
    );
    expect(
      nextNote(batches, 1, 'b1.4', forward: false),
      const NoteStop(1, 'b1.2'),
    );
    expect(nextNote(batches, 1, 'b1.2', forward: false), isNull);
    expect(
      nextNote(batches, 2, null, forward: false),
      const NoteStop(1, 'b1.4'),
    );
  });
}
