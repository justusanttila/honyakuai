import '../../input/domain/syosetu/narou_search_api.dart';

/// Where a proposed change stands.
enum ProposalState { waiting, applied, dismissed, undone }

/// A change to the library the chat proposed. The reader sees it as a card
/// and nothing happens until they apply it.
sealed class LibraryProposal {
  LibraryProposal({this.state = ProposalState.waiting});

  ProposalState state;

  /// What went wrong the last time it was applied.
  String? error;

  /// The change in a few words, for the model: what was applied or not.
  String get summary;

  String get _type;
  Map<String, Object?> _data();

  Map<String, dynamic> toJson() => {
    'type': _type,
    'state': state.name,
    ..._data(),
  };

  static LibraryProposal? fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> maps(Object? list) => [
      for (final item in list as List? ?? const [])
        if (item is Map) Map<String, dynamic>.from(item),
    ];
    try {
      final LibraryProposal proposal = switch (json['type']) {
        'shelves' => ShelfProposal(
          moves: [
            for (final m in maps(json['moves']))
              ShelfMove(
                projectId: m['project'] as int,
                title: '${m['title']}',
                shelf: '${m['shelf']}',
                remove: m['remove'] == true,
                chosen: m['chosen'] != false,
              ),
          ],
          newShelves: [for (final n in json['newShelves'] as List) '$n'],
          kept: {
            for (final e in (json['kept'] as Map? ?? const {}).entries)
              '${e.key}': (e.value as num).toInt(),
          },
          renames: [
            for (final r in maps(json['renames']))
              ShelfRename(
                shelfId: r['id'] as int,
                from: '${r['from']}',
                to: '${r['to']}',
              ),
          ],
          undo: json['undo'] is Map
              ? ShelfUndo.fromJson(json['undo'] as Map)
              : null,
        ),
        'titles' => TitleProposal([
          for (final t in maps(json['titles']))
            TitleChange(
              bookId: '${t['book']}',
              original: '${t['original']}',
              before: t['before'] as String?,
              after: '${t['after']}',
              chosen: t['chosen'] != false,
            ),
        ]),
        'import' => ImportProposal(
          link: '${json['link']}',
          title: '${json['title']}',
          englishTitle: json['english'] as String?,
          site: NovelSite.parse(json['site']) ?? NovelSite.narou,
        ),
        'queue' => QueueProposal(
          bookId: '${json['book']}',
          title: '${json['title']}',
          chapters: [for (final c in json['chapters'] as List) c as int],
          label: '${json['label']}',
          tokens: json['tokens'] as int?,
        ),
        _ => throw const FormatException(),
      };
      return proposal
        ..state =
            ProposalState.values.asNameMap()[json['state']] ??
            ProposalState.waiting;
    } catch (_) {
      return null; // From a newer build.
    }
  }
}

/// One series going on a shelf, or coming off it.
class ShelfMove {
  ShelfMove({
    required this.projectId,
    required this.title,
    required this.shelf,
    this.remove = false,
    this.chosen = true,
  });

  final int projectId;
  final String title;

  /// The shelf's name; one of the proposal's new shelves or one there is.
  final String shelf;
  final bool remove;

  /// Whether it is ticked in the card.
  bool chosen;

  Map<String, Object?> toJson() => {
    'project': projectId,
    'title': title,
    'shelf': shelf,
    if (remove) 'remove': true,
    if (!chosen) 'chosen': false,
  };
}

class ShelfRename {
  const ShelfRename({
    required this.shelfId,
    required this.from,
    required this.to,
  });

  final int shelfId;
  final String from;
  final String to;
}

/// What the shelves were before a [ShelfProposal] was applied.
class ShelfUndo {
  const ShelfUndo({
    required this.shelves,
    required this.created,
    required this.renamed,
  });

  /// The shelves each series in it was on, by series.
  final Map<int, List<int>> shelves;

  /// Shelves it made, which go again if they are empty then.
  final List<int> created;

  /// The old names of the shelves it renamed.
  final Map<int, String> renamed;

  Map<String, Object?> toJson() => {
    'shelves': {for (final e in shelves.entries) '${e.key}': e.value},
    'created': created,
    'renamed': {for (final e in renamed.entries) '${e.key}': e.value},
  };

  static ShelfUndo fromJson(Map<dynamic, dynamic> json) => ShelfUndo(
    shelves: {
      for (final e in (json['shelves'] as Map).entries)
        int.parse('${e.key}'): [for (final id in e.value as List) id as int],
    },
    created: [for (final id in json['created'] as List) id as int],
    renamed: {
      for (final e in (json['renamed'] as Map).entries)
        int.parse('${e.key}'): '${e.value}',
    },
  );
}

/// Series put on shelves and taken off them, new shelves, and new names
/// for shelves. It can't delete a shelf.
class ShelfProposal extends LibraryProposal {
  ShelfProposal({
    required this.moves,
    this.newShelves = const [],
    this.renames = const [],
    this.kept = const {},
    this.undo,
  });

  final List<ShelfMove> moves;

  /// Names of the shelves to make.
  final List<String> newShelves;
  final List<ShelfRename> renames;

  /// How many series already on each named shelf stay there.
  final Map<String, int> kept;

  /// Set once applied.
  ShelfUndo? undo;

  /// Every shelf the card lists, in the order proposed.
  List<String> get shelfNames => {
    ...newShelves,
    for (final move in moves)
      if (!move.remove) move.shelf,
  }.toList();

  Iterable<ShelfMove> get removals => moves.where((m) => m.remove);

  /// The shelf [move]'s series leaves in the same proposal, which makes
  /// the change a move.
  String? movedFrom(ShelfMove move) => removals
      .where((m) => m.projectId == move.projectId && m.chosen)
      .firstOrNull
      ?.shelf;

  bool get hasChosen =>
      moves.any((m) => m.chosen) ||
      renames.isNotEmpty ||
      (moves.isEmpty && newShelves.isNotEmpty);

  @override
  String get summary {
    final left = moves.where((m) => !m.chosen).toList();
    return 'the shelf changes'
        '${left.isEmpty ? '' : ', without ${left.map((m) => '"${m.title}" ${m.remove ? 'off' : 'on'} ${m.shelf}').take(20).join(', ')}'}';
  }

  @override
  String get _type => 'shelves';

  @override
  Map<String, Object?> _data() => {
    'moves': [for (final m in moves) m.toJson()],
    'newShelves': newShelves,
    'kept': kept,
    'renames': [
      for (final r in renames) {'id': r.shelfId, 'from': r.from, 'to': r.to},
    ],
    if (undo != null) 'undo': undo!.toJson(),
  };
}

class TitleChange {
  TitleChange({
    required this.bookId,
    required this.original,
    required this.before,
    required this.after,
    this.chosen = true,
  });

  final String bookId;
  final String original;

  /// The translated title it had; null without one.
  final String? before;
  final String after;
  bool chosen;
}

/// New titles for books.
class TitleProposal extends LibraryProposal {
  TitleProposal(this.titles);

  final List<TitleChange> titles;

  @override
  String get summary {
    final left = titles.where((t) => !t.chosen).toList();
    return 'the new titles'
        '${left.isEmpty ? '' : ', without ${left.map((t) => '"${t.after}"').take(20).join(', ')}'}';
  }

  @override
  String get _type => 'titles';

  @override
  Map<String, Object?> _data() => {
    'titles': [
      for (final t in titles)
        {
          'book': t.bookId,
          'original': t.original,
          'before': t.before,
          'after': t.after,
          if (!t.chosen) 'chosen': false,
        },
    ],
  };
}

/// A novel to import. Applying it opens the Import screen, where the
/// chapters are chosen.
class ImportProposal extends LibraryProposal {
  ImportProposal({
    required this.link,
    required this.title,
    required this.site,
    this.englishTitle,
  });

  final String link;
  final String title;
  final String? englishTitle;
  final NovelSite site;

  @override
  String get summary => 'importing "${englishTitle ?? title}"';

  @override
  String get _type => 'import';

  @override
  Map<String, Object?> _data() => {
    'link': link,
    'title': title,
    'english': englishTitle,
    'site': site.name,
  };
}

/// Chapters of a book to queue for translation.
class QueueProposal extends LibraryProposal {
  QueueProposal({
    required this.bookId,
    required this.title,
    required this.chapters,
    required this.label,
    this.tokens,
  });

  final String bookId;
  final String title;

  /// Chapter indices.
  final List<int> chapters;

  /// Which chapters they are, in words.
  final String label;

  /// The tokens of translation expected.
  final int? tokens;

  @override
  String get summary => 'queueing $label of "$title" for translation';

  @override
  String get _type => 'queue';

  @override
  Map<String, Object?> _data() => {
    'book': bookId,
    'title': title,
    'chapters': chapters,
    'label': label,
    'tokens': tokens,
  };
}
