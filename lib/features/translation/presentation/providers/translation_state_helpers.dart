part of 'translation_state_provider.dart';

String _generateBookId(String path) {
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i);
  }
  return hash.abs().toString();
}
