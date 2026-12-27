import 'dart:convert';

/// Where a queued book stands.
enum QueueItemStatus { waiting, running, done, failed }

/// A book, or some chapters of it, waiting to be translated after the run
/// before it. Books of any project can be queued: each is translated with
/// its own project's glossary.
class QueueItem {
  const QueueItem({
    required this.id,
    required this.bookId,
    required this.title,
    this.projectName,
    this.chapterIndices,
    this.translateMetadata = true,
    this.again = false,
    this.status = QueueItemStatus.waiting,
    this.message,
    this.chapterLabel,
    this.automatic = false,
  });

  /// Tells items apart, even two of the same book.
  final String id;

  final String bookId;
  final String title;
  final String? projectName;

  /// The chapters to translate, or null for every chapter not yet
  /// translated. Chapters that are already translated are left out either
  /// way, unless [again].
  final List<int>? chapterIndices;

  /// Whether the title, author and chapter titles go too (skipped when
  /// they are already translated).
  final bool translateMetadata;

  /// Whether the chosen chapters are translated anew where they have a
  /// translation, as the user asked for in Review.
  final bool again;

  final QueueItemStatus status;

  /// How the item ended, or why it failed.
  final String? message;

  /// Names the chosen chapters, such as their first and last titles.
  final String? chapterLabel;

  /// Whether HonyakuAI queued it by itself, to have the reader's next chapter
  /// ready. No notification says that it finished.
  final bool automatic;

  bool get isWaiting => status == QueueItemStatus.waiting;
  bool get isRunning => status == QueueItemStatus.running;
  bool get isFinished =>
      status == QueueItemStatus.done || status == QueueItemStatus.failed;

  /// What is translated, such as "Chapters 3–10, 12".
  String get scope {
    final chapters = chapterIndices;
    if (chapters == null) return 'All untranslated chapters';
    if (chapters.isEmpty) return 'Title and chapter titles';
    final count = chapters.length == 1
        ? '1 chapter'
        : '${chapters.length} chapters';
    final label = chapterLabel;
    return label == null || label.isEmpty ? count : '$count: $label';
  }

  QueueItem copyWith({
    QueueItemStatus? status,
    String? message,
    bool clearMessage = false,
    bool? automatic,
  }) => QueueItem(
    id: id,
    bookId: bookId,
    title: title,
    projectName: projectName,
    chapterIndices: chapterIndices,
    translateMetadata: translateMetadata,
    again: again,
    status: status ?? this.status,
    message: clearMessage ? null : message ?? this.message,
    chapterLabel: chapterLabel,
    automatic: automatic ?? this.automatic,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'bookId': bookId,
    'title': title,
    'projectName': projectName,
    'chapters': chapterIndices,
    'metadata': translateMetadata,
    'again': again,
    'status': status.name,
    'message': message,
    'chapterLabel': chapterLabel,
    'automatic': automatic,
  };

  static QueueItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final bookId = json['bookId'];
    final title = json['title'];
    if (id is! String || bookId is! String || title is! String) return null;
    final chapters = json['chapters'];
    return QueueItem(
      id: id,
      bookId: bookId,
      title: title,
      projectName: json['projectName'] as String?,
      chapterIndices: chapters is List
          ? [
              for (final c in chapters)
                if (c is int) c,
            ]
          : null,
      translateMetadata: json['metadata'] != false,
      again: json['again'] == true,
      status:
          QueueItemStatus.values
              .where((s) => s.name == json['status'])
              .firstOrNull ??
          QueueItemStatus.waiting,
      message: json['message'] as String?,
      chapterLabel: json['chapterLabel'] as String?,
      automatic: json['automatic'] == true,
    );
  }

  static String encodeList(List<QueueItem> items) =>
      jsonEncode([for (final item in items) item.toJson()]);

  static List<QueueItem> decodeList(String? text) {
    if (text == null || text.isEmpty) return const [];
    try {
      final list = jsonDecode(text);
      if (list is! List) return const [];
      return [for (final entry in list) ?QueueItem.fromJson(entry)];
    } on FormatException {
      return const [];
    }
  }
}

/// The queue: its items in order, and whether it is paused. A queue pauses
/// when a run is stopped by hand, and when the app starts with items still
/// waiting, so nothing starts on its own unasked.
class TranslationQueueState {
  const TranslationQueueState({this.items = const [], this.paused = false});

  final List<QueueItem> items;
  final bool paused;

  Iterable<QueueItem> get waiting => items.where((i) => i.isWaiting);
  QueueItem? get running => items.where((i) => i.isRunning).firstOrNull;
  bool get hasFinished => items.any((i) => i.isFinished);

  TranslationQueueState copyWith({List<QueueItem>? items, bool? paused}) =>
      TranslationQueueState(
        items: items ?? this.items,
        paused: paused ?? this.paused,
      );
}
