import 'package:drift/drift.dart';
import 'chapters_table.dart';
import 'batches_table.dart';

/// Chapter-Batch junction table for many-to-many relationship
@DataClassName('ChapterBatchJunctionData')
class ChapterBatchJunction extends Table {
  /// Auto-increment primary key
  IntColumn get id => integer().autoIncrement()();

  /// Foreign key to chapters table
  IntColumn get chapterId =>
      integer().references(Chapters, #id, onDelete: KeyAction.cascade)();

  /// Foreign key to batches table
  IntColumn get batchId =>
      integer().references(Batches, #id, onDelete: KeyAction.cascade)();

  /// Order of this chapter within the batch (for multi-chapter batches)
  IntColumn get sequenceOrder => integer()();

  /// Part number if chapter is split (nullable)
  /// e.g., 1, 2, 3 for "Chapter 5 Part 1", "Chapter 5 Part 2", etc.
  IntColumn get partNumber => integer().nullable()();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {chapterId, batchId, partNumber},
      ];
}
