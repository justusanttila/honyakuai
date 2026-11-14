import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'file_names.dart';

/// Whether the app runs on a phone or tablet, where files are reached
/// through the system's document picker instead of plain paths.
bool get isMobilePlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Thrown when the picked file is not one of the wanted kinds.
class WrongFileTypeException implements Exception {
  WrongFileTypeException(this.fileName, this.extensions);

  final String fileName;
  final List<String> extensions;

  @override
  String toString() =>
      '$fileName is not a ${extensions.map((e) => '.$e').join(' or ')} file';
}

/// Lets the user pick one file with one of [extensions] (without dots) and
/// returns its path, or null when nothing was picked.
///
/// On phones the picker hands over a temporary copy whose path changes with
/// every pick. Books are identified by their path and read again later, so
/// with [keepIn] the copy is moved to that folder of the app's documents,
/// where the same file name always gives the same path.
Future<String?> pickFileWithExtensions(
  List<String> extensions, {
  String? keepIn,
}) async {
  // Android's picker filters by MIME type and knows none for .yaml or
  // .epub on many devices, so everything is offered and checked afterwards.
  final result = await FilePicker.platform.pickFiles(
    type: isMobilePlatform ? FileType.any : FileType.custom,
    allowedExtensions: isMobilePlatform ? null : extensions,
  );
  final path = result?.files.single.path;
  if (path == null) return null;
  if (!isMobilePlatform) return path;

  final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
  if (!extensions.contains(extension)) {
    throw WrongFileTypeException(p.basename(path), extensions);
  }
  if (keepIn == null) return path;
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'HonyakuAI', keepIn));
  await dir.create(recursive: true);
  final kept = p.join(dir.path, p.basename(path));
  await File(path).copy(kept);
  try {
    await File(path).delete();
  } on FileSystemException {
    // The picker's cache is cleared by the system anyway.
  }
  return kept;
}

/// Asks where to save a file named [fileName] and has [write] produce it.
/// Returns where it was saved, or null when the dialog was dismissed.
///
/// Desktops give a path to write to. Phones give no writable path: the file
/// is written to a temporary folder first and its bytes are handed to the
/// system's save dialog.
Future<String?> saveFileWith({
  required String fileName,
  required String extension,
  String? dialogTitle,
  required Future<void> Function(String path) write,
}) async {
  // A long title (a Syosetu novel's, say) would otherwise fail with "file
  // name too long", on phones before the save dialog even opens.
  final dotExt = '.$extension';
  fileName = safeFileName(
    fileName.toLowerCase().endsWith(dotExt)
        ? fileName.substring(0, fileName.length - dotExt.length)
        : fileName,
    extension: extension,
  );
  if (!isMobilePlatform) {
    var path = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [extension],
    );
    if (path == null) return null;
    if (!path.toLowerCase().endsWith('.$extension')) path += '.$extension';
    await write(path);
    return path;
  }

  final temp = await getTemporaryDirectory();
  final dir = await Directory(p.join(temp.path, 'exports')).create();
  final file = File(p.join(dir.path, fileName));
  try {
    await write(file.path);
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: await file.readAsBytes(),
    );
    return saved == null ? null : fileName;
  } finally {
    if (await file.exists()) await file.delete();
  }
}
