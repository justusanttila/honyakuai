import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../services/app_logger.dart';
import 'library_proposal.dart';

/// The folder of the saved library chats, beside the database of the
/// library they are about: one JSON file for each.
const libraryChatsFolder = 'library_chats';

/// The keys the series and shelves of one library have in another, after
/// a merge.
typedef LibraryKeys = ({Map<int, int> series, Map<int, int> shelves});

/// Moves the chats that builds before kept for every account together, in
/// `HonyakuAI` in the documents folder, into the library in [library]. A
/// backup made by such a build brings them back there too.
///
/// Which library a shelf card in them was about isn't known, and series
/// and shelves are numbered anew in each, so those cards are closed.
Future<void> adoptSharedChats(Directory documents, Directory library) async {
  final own = p.join(documents.path, 'HonyakuAI');
  final shared = Directory(p.join(own, 'novel_searches'));
  // The single chat kept before chats were listed.
  final single = File(p.join(own, 'novel_search.json'));
  final to = p.join(library.path, libraryChatsFolder);
  if (await single.exists()) {
    final started = (await single.lastModified()).toUtc();
    await _rewrite(
      single,
      p.join(to, 'search-${started.microsecondsSinceEpoch}.json'),
      _closed,
    );
    await single.delete();
  }
  if (!await shared.exists()) return;
  for (final file in await _chatsIn(shared)) {
    await _rewrite(file, p.join(to, p.basename(file.path)), _closed);
    await file.delete();
  }
  if (await shared.list().isEmpty) await shared.delete();
}

/// Copies the chats of the library in [from] into the one in [to], which
/// it was merged into, with the [keys] its series and shelves got there. A
/// chat [to] has already stays.
Future<void> mergeChats(Directory from, Directory to, LibraryKeys keys) async {
  for (final file in await _chatsIn(
    Directory(p.join(from.path, libraryChatsFolder)),
  )) {
    final target = p.join(to.path, libraryChatsFolder, p.basename(file.path));
    if (await File(target).exists()) continue;
    await _rewrite(file, target, (card) {
      try {
        return _moved(card, keys);
      } catch (_) {
        return _closed(card); // Not a card as this build writes them.
      }
    });
  }
}

/// Closes the shelf cards of the chats beside a database that is replaced
/// by another one, whose series and shelves have other numbers.
Future<void> closeShelfCards(Directory library) async {
  for (final file in await _chatsIn(
    Directory(p.join(library.path, libraryChatsFolder)),
  )) {
    await _rewrite(file, file.path, _closed);
  }
}

Future<List<File>> _chatsIn(Directory folder) async => [
  if (await folder.exists())
    await for (final entry in folder.list())
      if (entry is File && entry.path.endsWith('.json')) entry,
];

/// Writes the chat in [file] to [target] with each of its shelf cards as
/// [change] gives it. One that can't be read goes as it is.
Future<void> _rewrite(
  File file,
  String target,
  Map<String, dynamic> Function(Map<String, dynamic> card) change,
) async {
  var text = await file.readAsBytes();
  try {
    final chat = jsonDecode(utf8.decode(text));
    if (chat is Map) {
      for (final round in chat['rounds'] as List? ?? const []) {
        if (round is! Map || round['proposals'] is! List) continue;
        round['proposals'] = [
          for (final card in round['proposals'] as List)
            card is Map && card['type'] == 'shelves'
                ? change(Map<String, dynamic>.from(card))
                : card,
        ];
      }
      text = utf8.encode(jsonEncode(chat));
    }
  } catch (e) {
    AppLogger().w('Could not read a saved library chat', error: e);
  }
  await Directory(p.dirname(target)).create(recursive: true);
  final temp = File('$target.tmp');
  await temp.writeAsBytes(text, flush: true);
  await temp.rename(target);
}

/// A shelf card that can't be applied or undone any more.
Map<String, dynamic> _closed(Map<String, dynamic> card) => {
  ...card,
  if (card['state'] == ProposalState.waiting.name)
    'state': ProposalState.dismissed.name,
}..remove('undo');

/// A shelf card with the numbers its series and shelves have in the
/// library it came to. One that was deleted before gets 0, which no row
/// has, and is left out when the card is applied.
Map<String, dynamic> _moved(Map<String, dynamic> card, LibraryKeys keys) {
  Map<String, dynamic> renumbered(
    Object? item,
    String name,
    Map<int, int> ids,
  ) {
    final map = Map<String, dynamic>.from(item as Map);
    return map..[name] = ids[map[name]] ?? 0;
  }

  final undo = card['undo'];
  return {
    ...card,
    'moves': [
      for (final move in card['moves'] as List? ?? const [])
        renumbered(move, 'project', keys.series),
    ],
    'renames': [
      for (final rename in card['renames'] as List? ?? const [])
        renumbered(rename, 'id', keys.shelves),
    ],
    if (undo is Map)
      'undo': {
        'shelves': {
          for (final e in (undo['shelves'] as Map).entries)
            if (keys.series[int.parse('${e.key}')] case final series?)
              '$series': [for (final id in e.value as List) ?keys.shelves[id]],
        },
        'created': [
          for (final id in undo['created'] as List) ?keys.shelves[id],
        ],
        'renamed': {
          for (final e in (undo['renamed'] as Map).entries)
            if (keys.shelves[int.parse('${e.key}')] case final shelf?)
              '$shelf': e.value,
        },
      },
  };
}
