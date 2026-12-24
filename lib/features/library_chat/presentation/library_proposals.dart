import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../translation/presentation/providers/novel_search.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../domain/library_proposal.dart';

final libraryProposalsProvider = Provider<LibraryProposals>(
  (ref) => LibraryProposals(ref),
);

/// Carries out what the reader approved in the library chat, and takes it
/// back.
class LibraryProposals {
  LibraryProposals(this._ref);

  final Ref _ref;

  AppDatabase get _db => _ref.read(databaseProvider);

  /// Applies [proposal] as it is ticked. An [ImportProposal] is only noted:
  /// its card opens the Import screen, which does the rest.
  Future<void> apply(LibraryProposal proposal) => _decide(
    proposal,
    ProposalState.applied,
    () => switch (proposal) {
      ShelfProposal() => _db.transaction(() => _applyShelves(proposal)),
      TitleProposal() => _db.transaction(
        () => _setTitles(proposal, (t) => t.after),
      ),
      ImportProposal() => Future.value(),
      // Not in a transaction: the run that starts would go on using it
      // after it ended.
      QueueProposal() =>
        _ref
            .read(translationQueueProvider.notifier)
            .add(bookId: proposal.bookId, chapterIndices: proposal.chapters),
    },
  );

  void dismiss(LibraryProposal proposal) {
    proposal.state = ProposalState.dismissed;
    _changed(proposal);
  }

  /// Puts everything back as it was before [proposal] was applied.
  Future<void> undo(LibraryProposal proposal) => _decide(
    proposal,
    ProposalState.undone,
    () => switch (proposal) {
      ShelfProposal(:final undo?) => _db.transaction(() => _undoShelves(undo)),
      TitleProposal() => _db.transaction(
        () => _setTitles(proposal, (t) => t.before),
      ),
      _ => Future.value(),
    },
  );

  /// The proposals being carried out, so a second tap does nothing: applied
  /// twice, a change would be undone to what the first tap made.
  final _deciding = Set<LibraryProposal>.identity();

  Future<void> _decide(
    LibraryProposal proposal,
    ProposalState next,
    Future<void> Function() work,
  ) async {
    if (proposal.state == next || !_deciding.add(proposal)) return;
    proposal.error = null;
    try {
      await work();
      proposal.state = next;
      _changed(proposal);
    } catch (e) {
      proposal.error = '$e';
      _ref.read(novelSearchProvider).proposalChanged(proposal, decided: false);
    } finally {
      _deciding.remove(proposal);
    }
  }

  void _changed(LibraryProposal proposal) =>
      _ref.read(novelSearchProvider).proposalChanged(proposal);

  Future<void> _applyShelves(ShelfProposal proposal) async {
    final dao = _db.shelvesDao;
    final before = {for (final s in await dao.getShelves()) s.id};
    // A series deleted since the proposal was made is left out.
    final series = {for (final p in await _db.projectsDao.getProjects()) p.id};
    final chosen = [
      for (final m in proposal.moves)
        if (m.chosen && series.contains(m.projectId)) m,
    ];
    final undo = ShelfUndo(
      shelves: {
        for (final project in {for (final m in chosen) m.projectId})
          project: (await dao.shelvesOf(project)).toList(),
      },
      created: [],
      renamed: {for (final r in proposal.renames) r.shelfId: r.from},
    );
    for (final rename in proposal.renames) {
      await dao.renameShelf(rename.shelfId, rename.to);
    }
    final newNames = {
      for (final r in proposal.renames) r.from.toLowerCase(): r.to,
    };
    final ids = <String, int>{};
    Future<int> shelfId(String name) async => ids[name] ??= await dao
        .createShelf(newNames[name.toLowerCase()] ?? name);

    // A new shelf nothing is ticked for isn't made, unless it was asked
    // for empty.
    for (final name in proposal.newShelves) {
      final proposed = proposal.moves.where((m) => m.shelf == name);
      if (proposed.isEmpty || proposed.any((m) => m.chosen)) {
        await shelfId(name);
      }
    }
    for (final move in chosen) {
      final id = await shelfId(move.shelf);
      move.remove
          ? await dao.removeFromShelf(id, move.projectId)
          : await dao.addToShelf(id, move.projectId);
    }
    undo.created.addAll([
      for (final s in await dao.getShelves())
        if (!before.contains(s.id)) s.id,
    ]);
    proposal.undo = undo;
  }

  Future<void> _undoShelves(ShelfUndo undo) async {
    final dao = _db.shelvesDao;
    final now = {for (final s in await dao.getShelves()) s.id};
    final series = {for (final p in await _db.projectsDao.getProjects()) p.id};
    for (final MapEntry(key: project, value: shelves) in undo.shelves.entries) {
      if (!series.contains(project)) continue;
      await dao.setShelves(project, shelves.toSet().intersection(now));
    }
    for (final MapEntry(key: id, value: name) in undo.renamed.entries) {
      if (now.contains(id)) await dao.renameShelf(id, name);
    }
    final filled = await dao.watchSeriesByShelf().first;
    for (final id in undo.created) {
      // One that got other series since stays.
      if (now.contains(id) && (filled[id] ?? const {}).isEmpty) {
        await dao.deleteShelf(id);
      }
    }
  }

  Future<void> _setTitles(
    TitleProposal proposal,
    String? Function(TitleChange) titleOf,
  ) async {
    for (final change in proposal.titles) {
      if (!change.chosen) continue;
      final title = titleOf(change) ?? '';
      title.isEmpty
          ? await _db.booksDao.clearTranslatedTitle(change.bookId)
          : await _db.booksDao.setTranslatedTitle(change.bookId, title);
    }
  }
}
