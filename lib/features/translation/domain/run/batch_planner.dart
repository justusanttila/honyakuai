import '../../../../core/database/daos/paragraphs_dao.dart';
import '../../data/models/translation_batch.dart';
import '../session/batch_sizing.dart';

/// Cuts what a run translates into batches, each about as large as the Max
/// batch size setting allows.
///
/// A batch ends where a chapter does when it can. Short chapters of a book
/// share one, and a chapter too long for one is cut into about equal parts,
/// between scenes where the author left a break near the cut.
class BatchPlanner {
  const BatchPlanner(this.measure, {this.oneChapterPerBatch = false});

  final BatchMeasure measure;

  /// For web novels, whose chapters each are a piece of their own.
  final bool oneChapterPerBatch;

  /// The batches for the chapters [chosen] (all when null) of the book with
  /// [lines]. Only untranslated paragraphs are taken, except from the
  /// chapters in [again], which are translated anew as a whole. Numbers
  /// start at [firstNumber].
  List<TranslationBatch> plan(
    Iterable<PlanLine> lines, {
    Set<int>? chosen,
    Set<int> again = const {},
    int firstNumber = 0,
  }) {
    final chapters = <int, List<_Unit>>{};
    _Unit? last;
    for (final line in lines) {
      if (chosen != null && !chosen.contains(line.chapterIndex)) continue;
      if (line.joined && last != null && last.chapterId == line.chapterId) {
        last.length += line.length;
        continue;
      }
      (chapters[line.chapterIndex] ??= []).add(last = _Unit(line));
    }

    final batches = <TranslationBatch>[];
    var shared = <List<_Unit>>[];
    var sharedSize = 0;
    void add(List<List<_Unit>> parts, String label) => batches.add(
      TranslationBatch(
        number: firstNumber + batches.length,
        label: label,
        parts: [
          for (final part in parts)
            BatchPart(
              chapterId: part.first.chapterId,
              chapterIndex: part.first.chapterIndex,
              rows: {for (final unit in part) unit.id},
              again: again.contains(part.first.chapterIndex),
            ),
        ],
        answerTokens: parts.fold(0, (sum, part) => sum + _size(part)),
        paragraphs: parts.fold(
          0,
          (sum, part) => sum + part.where((unit) => !unit.isPicture).length,
        ),
      ),
    );
    void closeShared() {
      if (shared.isEmpty) return;
      final from = shared.first.first.chapterIndex + 1;
      final to = shared.last.first.chapterIndex + 1;
      add(shared, from == to ? 'Chapter $from' : 'Chapters $from–$to');
      shared = [];
      sharedSize = 0;
    }

    for (final index in chapters.keys.toList()..sort()) {
      final todo = [
        for (final unit in chapters[index]!)
          if (again.contains(index) || !unit.translated) unit,
      ];
      if (todo.isEmpty) continue;
      final size = _size(todo);
      if (size > measure.maxAnswerTokens) {
        closeShared();
        final parts = _cut(todo);
        for (final (i, part) in parts.indexed) {
          add([part], 'Chapter ${index + 1}, part ${i + 1} of ${parts.length}');
        }
        continue;
      }
      if (oneChapterPerBatch || sharedSize + size > measure.maxAnswerTokens) {
        closeShared();
      }
      shared.add(todo);
      sharedSize += size;
    }
    closeShared();
    return batches;
  }

  int _size(Iterable<_Unit> units) {
    var characters = 0;
    var paragraphs = 0;
    for (final unit in units) {
      if (unit.isPicture) continue;
      characters += unit.length;
      paragraphs++;
    }
    return measure.answerTokens(characters: characters, paragraphs: paragraphs);
  }

  List<List<_Unit>> _cut(List<_Unit> units) {
    final sizes = [
      for (final unit in units) _size([unit]),
    ];
    final max = measure.maxAnswerTokens;
    final parts = <List<_Unit>>[];
    var from = 0;
    var left = sizes.fold(0, (sum, size) => sum + size);
    while (left > max && from < units.length - 1) {
      final target = left / (left / max).ceil();
      var size = 0;
      int? cut;
      var cutSize = 0;
      double? best;
      for (var i = from; i < units.length - 1; i++) {
        size += sizes[i];
        if (size > max && cut != null) break;
        // A break between scenes a quarter of a part off still beats a cut
        // within a scene at the very middle.
        final away =
            (size - target).abs() + (units[i + 1].gapBefore ? 0 : target / 4);
        if (best == null || away < best) {
          best = away;
          cut = i + 1;
          cutSize = size;
        }
        if (size > max) break;
      }
      parts.add(units.sublist(from, cut));
      from = cut!;
      left -= cutSize;
    }
    parts.add(units.sublist(from));
    return parts;
  }
}

/// A paragraph: a line and those joined to it.
class _Unit {
  _Unit(PlanLine line)
    : id = line.id,
      chapterId = line.chapterId,
      chapterIndex = line.chapterIndex,
      length = line.length,
      gapBefore = line.gapBefore,
      translated = line.translated,
      isPicture = line.isPicture;

  final int id;
  final int chapterId;
  final int chapterIndex;
  int length;
  final bool gapBefore;
  final bool translated;
  final bool isPicture;
}
