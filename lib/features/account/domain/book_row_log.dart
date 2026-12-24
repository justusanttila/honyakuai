import 'dart:typed_data';

import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';

import '../../../core/sync/sync_tables.dart';
import 'library_names.dart';

/// HonyakuAI's rows in the account's change log. Each book is a script of
/// its own in the account's library project (whose id is the account's,
/// so every device finds the same one without asking); the series and
/// their glossaries are the library's own script.
///
/// [directory] and [store] are encrypted_sync's sealing wrappers, so a
/// batch is sealed before it leaves the device and the server holds only
/// ids, positions and sizes. A book's script title is its id, sealed too.
class BookRowLog implements PagedRowLog {
  BookRowLog({
    required this.directory,
    required this.store,
    required this.names,
    required this.deviceId,
  });

  final CloudDirectory directory;
  final CloudDocumentStore store;
  final LibraryNames names;
  final String deviceId;

  String get libraryId => names.libraryId;

  /// The scripts made and joined since this log was made: the calls that
  /// do it are no-ops when repeated, so a restart only repeats them once.
  final _ready = <String>{};
  bool _claimed = false;

  /// What goes into a deleted book's script is the book sent whole again,
  /// by a device that translated or read it after the deletion or imported
  /// it again: the script comes back for it.
  @override
  Future<int> commit(String scope, String id, Uint8List bytes) async {
    Future<int> send(String script) => store.commitBatch(
      script,
      batchId: id,
      peerId: deviceId,
      framingVersion: rowBatchFormat,
      changeVersion: rowBatchFormat,
      changeCount: 1,
      payload: bytes,
    );
    try {
      return await send(await join(scope, restore: true));
    } on CloudGone {
      return send(await _restore(scope));
    }
  }

  /// A deleted book's log has nothing more to read: its deletion came in
  /// the library's.
  @override
  Future<List<LoggedBatch>> after(String scope, int position) async {
    final String script;
    try {
      script = await join(scope);
    } on CloudGone {
      return const [];
    }
    return read(script, position);
  }

  /// How many batches a page asks for, by script. A novel's first sync made
  /// batches of megabytes, where a few are a page; one translated here a
  /// chapter at a time has thousands of small ones.
  final _pageSizes = <String, int>{};
  static const _firstPage = 8;
  static const _largestPage = 200;
  static const _smallPage = 512 * 1024;
  static const _largePage = 4 * 1024 * 1024;

  @override
  Future<List<LoggedBatch>> page(String scope, int position) async {
    try {
      final script = await join(scope);
      final limit = _pageSizes[script] ?? _firstPage;
      final page = await store.batchesAfter(script, position, limit: limit);
      final bytes = page.fold(0, (sum, batch) => sum + batch.payload.length);
      if (page.length == limit && bytes < _smallPage) {
        _pageSizes[script] = (limit * 4).clamp(1, _largestPage);
      } else if (bytes > _largePage) {
        _pageSizes[script] = (limit ~/ 2).clamp(1, _largestPage);
      }
      return [
        for (final batch in page) LoggedBatch(batch.position, batch.payload),
      ];
    } on CloudGone {
      return const [];
    }
  }

  /// The batches of [script] after [position], in order.
  Future<List<LoggedBatch>> read(String script, int position) async {
    final batches = <LoggedBatch>[];
    for (var from = position; ;) {
      final List<CommittedBatch> page;
      try {
        page = await store.batchesAfter(script, from);
      } on CloudGone {
        return batches;
      }
      if (page.isEmpty) return batches;
      for (final batch in page) {
        batches.add(LoggedBatch(batch.position, batch.payload));
      }
      from = page.last.position;
    }
  }

  Future<String> _restore(String scope) async {
    final script = await _scriptOf(scope);
    await directory.restoreScript(script);
    _ready.remove(script);
    return join(scope);
  }

  Future<String> _scriptOf(String scope) async =>
      scope == libraryScope ? libraryId : await names.scriptOf(scope);

  /// Makes the library when this device is the first to sync.
  Future<void> claimLibrary() async {
    if (_claimed) return;
    await directory.claimProject(libraryId, 'Library');
    _claimed = true;
  }

  /// The script of [scope], made in the library when this device is the
  /// first to sync it, with this device registered as a writer in it. With
  /// [restore], a script deleted in the cloud comes back.
  Future<String> join(String scope, {bool restore = false}) async {
    await claimLibrary();
    final script = await _scriptOf(scope);
    if (_ready.contains(script)) return script;
    try {
      await directory.addScript(script, libraryId, scope);
    } on CloudGone {
      if (!restore) rethrow;
      await directory.restoreScript(script);
    }
    await store.registerPeer(script, peerId: deviceId, deviceId: deviceId);
    _ready.add(script);
    return script;
  }
}
