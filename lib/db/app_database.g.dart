// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class GlossaryEntryAdapter extends TypeAdapter<GlossaryEntry> {
  @override
  final int typeId = 0;

  @override
  GlossaryEntry read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return GlossaryEntry(
      term: fields[0] as String,
      preferredEn: fields[3] as String,
      aliases: (fields[6] as List).cast<String>(),
      updatedAt: fields[8] as DateTime,
      reading: fields[1] as String?,
      pos: fields[2] as String?,
      notes: fields[4] as String?,
      priority: fields[5] as int,
      lastSeenChapter: fields[7] as String?,
      isSystem: fields[9] as bool,
    );
  }

  @override
  void write(BinaryWriter writer, GlossaryEntry obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.term)
      ..writeByte(1)
      ..write(obj.reading)
      ..writeByte(2)
      ..write(obj.pos)
      ..writeByte(3)
      ..write(obj.preferredEn)
      ..writeByte(4)
      ..write(obj.notes)
      ..writeByte(5)
      ..write(obj.priority)
      ..writeByte(6)
      ..write(obj.aliases)
      ..writeByte(7)
      ..write(obj.lastSeenChapter)
      ..writeByte(8)
      ..write(obj.updatedAt)
      ..writeByte(9)
      ..write(obj.isSystem);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GlossaryEntryAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ChapterSummaryAdapter extends TypeAdapter<ChapterSummary> {
  @override
  final int typeId = 1;

  @override
  ChapterSummary read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChapterSummary(
      chapterId: fields[0] as String,
      title: fields[1] as String,
      summary: fields[2] as String,
      updatedAt: fields[3] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, ChapterSummary obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.chapterId)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.summary)
      ..writeByte(3)
      ..write(obj.updatedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChapterSummaryAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class BookMetadataAdapter extends TypeAdapter<BookMetadata> {
  @override
  final int typeId = 2;

  @override
  BookMetadata read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return BookMetadata(
      title: fields[0] as String,
      author: fields[1] as String,
      updatedAt: fields[3] as DateTime,
      overallSummary: fields[2] as String,
      translatedTitles: (fields[4] as Map).cast<String, String>(),
    );
  }

  @override
  void write(BinaryWriter writer, BookMetadata obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.title)
      ..writeByte(1)
      ..write(obj.author)
      ..writeByte(2)
      ..write(obj.overallSummary)
      ..writeByte(3)
      ..write(obj.updatedAt)
      ..writeByte(4)
      ..write(obj.translatedTitles);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BookMetadataAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class TranslatedChapterAdapter extends TypeAdapter<TranslatedChapter> {
  @override
  final int typeId = 3;

  @override
  TranslatedChapter read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return TranslatedChapter(
      chapterId: fields[0] as String,
      chapterIndex: fields[1] as int,
      originalTitle: fields[2] as String,
      translatedHtml: fields[4] as String,
      footnotes: fields[5] as String,
      imageRefs: (fields[6] as List).cast<String>(),
      translatedAt: fields[7] as DateTime,
      pageType: fields[8] as String,
      translatedTitle: fields[3] as String?,
      sourceHref: fields[9] as String?,
      originalFilename: fields[10] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, TranslatedChapter obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.chapterId)
      ..writeByte(1)
      ..write(obj.chapterIndex)
      ..writeByte(2)
      ..write(obj.originalTitle)
      ..writeByte(3)
      ..write(obj.translatedTitle)
      ..writeByte(4)
      ..write(obj.translatedHtml)
      ..writeByte(5)
      ..write(obj.footnotes)
      ..writeByte(6)
      ..write(obj.imageRefs)
      ..writeByte(7)
      ..write(obj.translatedAt)
      ..writeByte(8)
      ..write(obj.pageType)
      ..writeByte(9)
      ..write(obj.sourceHref)
      ..writeByte(10)
      ..write(obj.originalFilename);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TranslatedChapterAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
