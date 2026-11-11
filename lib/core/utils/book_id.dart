/// The id a book is stored under: a deterministic hash of its file path,
/// lowercased for case-insensitive file systems.
String bookIdForPath(String path) {
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}
