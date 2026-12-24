import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/paragraphs_dao.dart';
import '../../books/domain/book_details_service.dart';
import '../../input/domain/syosetu/narou_search_api.dart';
import '../../input/domain/syosetu/chapter_numbers.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import 'library_book.dart';
import 'library_proposal.dart';

/// What a library tool gave back: text for the model, and a change for
/// the reader to approve.
class LibraryToolAnswer {
  const LibraryToolAnswer(this.text, {this.proposal, this.isError = false});

  const LibraryToolAnswer.error(this.text) : proposal = null, isError = true;

  final String text;
  final LibraryProposal? proposal;
  final bool isError;
}

/// Finds a novel an earlier search in the chat returned.
typedef FoundNovelLookup = FoundNovel? Function(Map<String, dynamic> args);

/// The chat's tools for the reader's own library. They read the books and
/// shelves; whatever would change something becomes a [LibraryProposal].
/// There is none for deleting.
class LibraryTools {
  LibraryTools(
    this._db, {
    required this.books,
    required this.details,
    required this.lastRead,
    this.estimateTokens,
  });

  final AppDatabase _db;

  /// The library as the chat is told of it.
  final List<LibraryBook> Function() books;
  final BookDetailsService details;

  /// When each book was last read.
  final Map<String, DateTime> Function() lastRead;

  /// The tokens translating these chapters is expected to take.
  final Future<int?> Function(String bookId, List<ChapterCounts> chapters)?
  estimateTokens;

  static const listTool = 'list_library';
  static const booksTool = 'read_library_books';
  static const shelvesTool = 'propose_shelves';
  static const titlesTool = 'propose_titles';
  static const importTool = 'propose_import';
  static const checkTool = 'check_new_chapters';
  static const queueTool = 'propose_translation';

  static const _names = {
    listTool,
    booksTool,
    shelvesTool,
    titlesTool,
    importTool,
    checkTool,
    queueTool,
  };

  static bool has(String tool) => _names.contains(tool);

  /// Books [booksTool] describes in one call.
  static const booksPerCall = 60;

  /// Books [checkTool] looks up in one call: each is a request to its site.
  static const checksPerCall = 10;

  /// What the chat shows while [tool] runs.
  static String activity(String tool) => switch (tool) {
    checkTool => 'Checking for new chapters…',
    shelvesTool => 'Sorting shelves…',
    titlesTool => 'Writing titles…',
    _ => 'Looking through your library…',
  };

  Future<LibraryToolAnswer> run(
    String tool,
    Map<String, dynamic> args, {
    required BookNames names,
    required FoundNovelLookup found,
  }) async {
    try {
      return switch (tool) {
        listTool => await _list(names),
        booksTool => await _books(args, names),
        shelvesTool => await _shelves(args, names),
        titlesTool => await _titles(args, names),
        importTool => _import(args, names, found),
        checkTool => await _check(args, names),
        queueTool => await _queue(args, names),
        _ => const LibraryToolAnswer.error('Unknown tool.'),
      };
    } on _Refusal catch (e) {
      return LibraryToolAnswer.error(e.message);
    }
  }

  static String _day(DateTime d) =>
      d.toLocal().toIso8601String().substring(0, 10);

  /// Every book with how much of it is here, translated and read.
  Future<LibraryToolAnswer> _list(BookNames names) async {
    final rows = {for (final b in await _db.booksDao.getAllBooks()) b.id: b};
    final counts = await _db.paragraphsDao.watchChapterCounts().first;
    final read = lastRead();
    final lines = <String>[];
    for (final book in books()) {
      final row = rows[book.id];
      if (row == null) continue;
      final count = counts[book.id];
      final stored = count?.stored ?? 0;
      final total = row.totalChapters;
      final at = readingChapter(row);
      lines.add(
        [
          '${names.of(book.id)} ${book.describe()}',
          '${row.readAsIs ? '' : '${count?.translated ?? 0} translated of '}'
              '$stored chapters'
              '${total != null && total > stored ? ' ($total on the site)' : ''}',
          if (row.storyStatus != null) 'story ${row.storyStatus}',
          if (at != null) 'read to chapter ${at + 1}',
          if (read[book.id] case final at?) 'last read ${_day(at)}',
          'added ${_day(row.createdAt)}',
        ].join('; '),
      );
    }
    final shelves = await _db.shelvesDao.getShelves();
    return LibraryToolAnswer(
      [
        shelves.isEmpty
            ? 'There are no shelves yet.'
            : 'Shelves: ${shelves.map((s) => s.name).join(', ')}.',
        if (lines.isEmpty) 'The library is empty.' else ...lines,
      ].join('\n'),
    );
  }

  /// The tags and synopsis of the named books.
  Future<LibraryToolAnswer> _books(
    Map<String, dynamic> args,
    BookNames names,
  ) async {
    final ids = _bookIds(args['books'], names);
    if (ids.isEmpty) throw const _Refusal('Name the books, such as b1.');
    final some = ids.take(booksPerCall).toList();
    // A few books get their whole synopsis, many only how it starts.
    final chars = some.length <= 5 ? 4000 : 220;
    final out = <String>[];
    for (final id in some) {
      final book = await _db.booksDao.getBook(id);
      if (book == null) continue;
      final tags = book.translatedTagList.isNotEmpty
          ? book.translatedTagList
          : book.tagList;
      final synopsis = (book.translatedSynopsis ?? book.synopsis ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      out.add(
        [
          '${names.of(id)} ${book.shownTitle}'
              '${(book.author ?? '').isEmpty ? '' : ' / ${book.author}'}',
          if (tags.isNotEmpty) 'Tags: ${tags.join(', ')}',
          if (synopsis.isNotEmpty)
            'Synopsis: ${synopsis.length > chars ? '${synopsis.substring(0, chars)}…' : synopsis}',
          if (some.length <= 5 && book.sourceUrl != null)
            'Page: ${book.sourceUrl}',
        ].join('\n'),
      );
    }
    return LibraryToolAnswer(
      [
        ...out,
        if (ids.length > some.length)
          '(Only $booksPerCall books at a time; ask for the rest again.)',
      ].join('\n'),
    );
  }

  /// The objects in the list [args] has under [name]. A model may give a
  /// single one without its list.
  static Iterable<Map<dynamic, dynamic>> _items(
    Map<String, dynamic> args,
    String name,
  ) {
    final value = args[name];
    if (value != null && value is! List && value is! Map) {
      throw _Refusal('$name must be a list of objects.');
    }
    return (value is List ? value : [?value]).whereType<Map>();
  }

  List<String> _bookIds(Object? value, BookNames names) {
    final list = value is List ? value : [?value];
    final unknown = <String>[];
    final ids = <String>{};
    for (final name in list) {
      final id = names.idOf(name);
      id == null ? unknown.add('$name') : ids.add(id);
    }
    if (unknown.isNotEmpty) {
      throw _Refusal(
        'No book is called ${unknown.join(', ')}. Use the names list_library '
        'gives, such as b1.',
      );
    }
    return ids.toList();
  }

  Future<LibraryToolAnswer> _shelves(
    Map<String, dynamic> args,
    BookNames names,
  ) async {
    final existing = await _db.shelvesDao.getShelves();
    final series = await _db.shelvesDao.watchSeriesByShelf().first;
    Shelf? shelfNamed(String name) => existing
        .where((s) => s.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    final all = {for (final b in await _db.booksDao.getAllBooks()) b.id: b};
    final projects = {
      for (final p in await _db.projectsDao.getProjects()) p.id: p.name,
    };
    String titleOf(int project) {
      final inIt = all.values.where((b) => b.projectId == project).toList();
      return inIt.length == 1
          ? inIt.single.shownTitle
          : projects[project] ?? '';
    }

    final moves = <ShelfMove>[];
    final created = <String>[];
    final kept = <String, int>{};
    for (final item in _items(args, 'shelves')) {
      var name = '${item['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final shelf = shelfNamed(name);
      name = shelf?.name ?? name;
      final on = series[shelf?.id] ?? const <int>{};
      Set<int> projectsOf(Object? books) => {
        for (final id in _bookIds(books ?? const [], names))
          ?all[id]?.projectId,
      };
      final off = projectsOf(item['remove']).intersection(on);
      final add = projectsOf(item['add']).difference(on).difference(off);
      if (shelf == null && !created.contains(name)) created.add(name);
      kept[name] = on.length - off.length;
      moves.addAll([
        for (final p in add)
          ShelfMove(projectId: p, title: titleOf(p), shelf: name),
        for (final p in off)
          ShelfMove(projectId: p, title: titleOf(p), shelf: name, remove: true),
      ]);
    }
    final renames = <ShelfRename>[];
    for (final item in _items(args, 'rename')) {
      final to = '${item['to'] ?? ''}'.trim();
      final shelf = shelfNamed('${item['from'] ?? ''}'.trim());
      if (shelf == null) {
        throw _Refusal('There is no shelf called "${item['from']}".');
      }
      final other = shelfNamed(to);
      if (to.isEmpty || (other != null && other.id != shelf.id)) {
        throw _Refusal('"${shelf.name}" can\'t be renamed to "$to".');
      }
      renames.add(ShelfRename(shelfId: shelf.id, from: shelf.name, to: to));
    }
    if (moves.isEmpty && created.isEmpty && renames.isEmpty) {
      throw const _Refusal(
        'That changes nothing: the books are on those shelves already.',
      );
    }
    return _proposed(
      ShelfProposal(
        moves: moves,
        newShelves: created,
        renames: renames,
        kept: kept,
      ),
    );
  }

  Future<LibraryToolAnswer> _titles(
    Map<String, dynamic> args,
    BookNames names,
  ) async {
    final changes = <TitleChange>[];
    for (final item in _items(args, 'titles')) {
      final id = _bookIds([item['book']], names).single;
      final title = '${item['title'] ?? ''}'.trim();
      final book = await _db.booksDao.getBook(id);
      if (book == null || title.isEmpty || title == book.shownTitle) continue;
      changes.add(
        TitleChange(
          bookId: id,
          original: book.title,
          before: book.translatedTitle,
          after: title,
        ),
      );
    }
    if (changes.isEmpty) {
      throw const _Refusal('That changes no title.');
    }
    return _proposed(TitleProposal(changes));
  }

  LibraryToolAnswer _import(
    Map<String, dynamic> args,
    BookNames names,
    FoundNovelLookup found,
  ) {
    final english = '${args['english_title'] ?? ''}'.trim();
    final link = '${args['link'] ?? ''}'.trim();
    final novel = found(args);
    if (novel != null && !novel.site.imports) {
      throw const _Refusal(
        'Novels from this site can\'t be imported, only looked at there.',
      );
    }
    final ref = SyosetuNovelRef.fromUserInput(novel?.link ?? link);
    if (ref == null) {
      throw const _Refusal(
        'Give the site and code of a novel your searches returned, or a '
        'link to a Syosetu or Kakuyomu novel.',
      );
    }
    return _proposed(
      ImportProposal(
        link: novel?.link ?? link,
        title: novel?.title ?? (english.isEmpty ? link : english),
        englishTitle: english.isEmpty ? null : english,
        site:
            novel?.site ??
            (ref.isKakuyomu
                ? NovelSite.kakuyomu
                : ref.isR18
                ? NovelSite.r18
                : NovelSite.narou),
      ),
    );
  }

  /// Asks the sites how many chapters there are now. Loads none.
  Future<LibraryToolAnswer> _check(
    Map<String, dynamic> args,
    BookNames names,
  ) async {
    final ids = _bookIds(args['books'], names);
    if (ids.isEmpty) throw const _Refusal('Name the books, such as b1.');
    final counts = await _db.paragraphsDao.watchChapterCounts().first;
    final out = <String>[];
    for (final id in ids.take(checksPerCall)) {
      final before = await _db.booksDao.getBook(id);
      if (before == null) continue;
      if (!before.isWebNovel) {
        out.add('${names.of(id)}: a book file, which gets no new chapters.');
        continue;
      }
      final answered = await details.refresh(id);
      final book = await _db.booksDao.getBook(id);
      final total = book?.totalChapters;
      final stored = counts[id]?.stored ?? 0;
      out.add(
        !answered
            ? '${names.of(id)}: the site did not answer.'
            : '${names.of(id)}: ${total ?? '?'} chapters on the site, $stored '
                  'loaded; story ${book?.storyStatus ?? 'status unknown'}'
                  '${book?.latestChapterAt == null ? '' : '; latest chapter ${_day(book!.latestChapterAt!)}'}',
      );
    }
    return LibraryToolAnswer(
      [
        ...out,
        if (ids.length > checksPerCall)
          '(Only $checksPerCall books at a time; ask for the rest again.)',
      ].join('\n'),
    );
  }

  Future<LibraryToolAnswer> _queue(
    Map<String, dynamic> args,
    BookNames names,
  ) async {
    final id = _bookIds([args['book']], names).single;
    final book = await _db.booksDao.getBook(id);
    if (book == null) throw const _Refusal('That book is gone.');
    if (book.downloadState != null) {
      throw const _Refusal(
        'The book is only in the cloud. The reader has to download it on its '
        'page first.',
      );
    }
    int? number(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    // A novel imported from a later chapter keeps its site's numbers.
    final offset =
        (book.isWebNovel ? (await HeldChapters.of(_db, id))?.first ?? 1 : 1) -
        1;
    final from = number(args['from_chapter']) ?? 1;
    final to = number(args['to_chapter']);
    final chosen = [
      for (final c in await _db.paragraphsDao.countsOf(id))
        if (c.chapterIndex + 1 + offset >= from &&
            (to == null || c.chapterIndex + 1 + offset <= to) &&
            !c.isTranslated)
          c,
    ];
    if (chosen.isEmpty) {
      throw const _Refusal(
        'No untranslated chapters there. New chapters on the site have to '
        'be loaded first.',
      );
    }
    final first = chosen.first.chapterIndex + 1 + offset;
    final last = chosen.last.chapterIndex + 1 + offset;
    return _proposed(
      QueueProposal(
        bookId: id,
        title: book.shownTitle,
        chapters: [for (final c in chosen) c.chapterIndex],
        label: chosen.length == 1
            ? 'chapter $first'
            : '${chosen.length} chapters ($first to $last)',
        tokens: await estimateTokens?.call(id, chosen),
      ),
    );
  }

  static LibraryToolAnswer _proposed(LibraryProposal proposal) =>
      LibraryToolAnswer(
        'Shown to the reader as a card. Nothing has changed: they apply it, '
        'untick parts of it or say what to change. Finish with one or two '
        'sentences, without listing what the card shows.',
        proposal: proposal,
      );

  static const _bookName = {'type': 'string', 'description': 'Such as b3.'};
  static const _bookNamesSchema = {
    'type': 'array',
    'items': {'type': 'string'},
    'description': 'Books by the names in this chat, such as b3.',
  };

  static final definitions = [
    mpa.ToolDefinition(
      name: listTool,
      description:
          'Lists every book in the reader\'s library with its shelves, how '
          'many chapters are loaded and translated, how far it is read and '
          'when it was last read.',
      inputSchema: {'type': 'object', 'properties': <String, Object?>{}},
    ),
    mpa.ToolDefinition(
      name: booksTool,
      description:
          'The author, tags and synopsis of books in the library: whole for '
          'up to 5 books, the start of it for up to $booksPerCall.',
      inputSchema: {
        'type': 'object',
        'properties': {'books': _bookNamesSchema},
        'required': ['books'],
      },
    ),
    mpa.ToolDefinition(
      name: shelvesTool,
      description:
          'Proposes changes to shelves: books to put on or take off them, '
          'new shelves (any name there is no shelf for), and new names. All '
          'of it goes in one call and shows as one card.',
      inputSchema: {
        'type': 'object',
        'properties': {
          'shelves': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                'add': _bookNamesSchema,
                'remove': _bookNamesSchema,
              },
              'required': ['name'],
            },
          },
          'rename': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'from': {'type': 'string'},
                'to': {'type': 'string'},
              },
              'required': ['from', 'to'],
            },
          },
        },
      },
    ),
    mpa.ToolDefinition(
      name: titlesTool,
      description:
          'Proposes titles for books in the library, to translate one or '
          'change it. The original title is kept beside it.',
      inputSchema: {
        'type': 'object',
        'properties': {
          'titles': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'book': _bookName,
                'title': {'type': 'string'},
              },
              'required': ['book', 'title'],
            },
          },
        },
        'required': ['titles'],
      },
    ),
    mpa.ToolDefinition(
      name: importTool,
      description:
          'Offers to import a novel the reader asked to import: one from '
          'your searches by site and code, or a Syosetu or Kakuyomu link. '
          'Search results have an Import button already.',
      inputSchema: {
        'type': 'object',
        'properties': {
          'site': {
            'type': 'string',
            'enum': ['narou', 'r18', 'kakuyomu'],
          },
          'ncode': {'type': 'string'},
          'link': {'type': 'string'},
          'english_title': {'type': 'string'},
        },
      },
    ),
    mpa.ToolDefinition(
      name: checkTool,
      description:
          'Asks the sites of web novels in the library how many chapters '
          'they have now, up to $checksPerCall books. Loads none.',
      inputSchema: {
        'type': 'object',
        'properties': {'books': _bookNamesSchema},
        'required': ['books'],
      },
    ),
    mpa.ToolDefinition(
      name: queueTool,
      description:
          'Offers to queue the untranslated chapters of a book, or those in '
          'a range, for translation. It spends many tokens, so only when '
          'the reader asks for it.',
      inputSchema: {
        'type': 'object',
        'properties': {
          'book': _bookName,
          'from_chapter': {'type': 'integer'},
          'to_chapter': {'type': 'integer'},
        },
        'required': ['book'],
      },
    ),
  ];
}

class _Refusal implements Exception {
  const _Refusal(this.message);
  final String message;
}
