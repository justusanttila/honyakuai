import 'dart:typed_data';

import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';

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
class BookRowLog implements RowLog {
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

  @override
  Future<int> commit(String scope, String id, Uint8List bytes) async {
    final script = await join(scope);
    return store.commitBatch(
      script,
      batchId: id,
      peerId: deviceId,
      framingVersion: rowBatchFormat,
      changeVersion: rowBatchFormat,
      changeCount: 1,
      payload: bytes,
    );
  }

  @override
  Future<List<LoggedBatch>> after(String scope, int position) async {
    final script = await join(scope);
    final batches = <LoggedBatch>[];
    for (var from = position; ;) {
      final page = await store.batchesAfter(script, from);
      if (page.isEmpty) return batches;
      for (final batch in page) {
        batches.add(LoggedBatch(batch.position, batch.payload));
      }
      from = page.last.position;
    }
  }

  /// Makes the library when this device is the first to sync.
  Future<void> claimLibrary() async {
    if (_claimed) return;
    await directory.claimProject(libraryId, 'Library');
    _claimed = true;
  }

  /// The script of [scope], made in the library when this device is the
  /// first to sync it, with this device registered as a writer in it.
  Future<String> join(String scope) async {
    await claimLibrary();
    final script = scope == libraryScope
        ? libraryId
        : await names.scriptOf(scope);
    if (_ready.contains(script)) return script;
    await directory.addScript(script, libraryId, scope);
    await store.registerPeer(script, peerId: deviceId, deviceId: deviceId);
    _ready.add(script);
    return script;
  }
}
