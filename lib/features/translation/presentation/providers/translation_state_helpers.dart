part of 'translation_state_provider.dart';

String _generateBookId(String path) => bookIdForPath(path);

/// A short, readable reason for a batch's last failure.
String describeBatchFailure(Object? error) {
  if (error == null) return 'Unknown error.';
  if (error is BatchChecksFailedException) {
    return error.issues.map((i) => i.describe()).join('\n');
  }
  if (error is mpa.ToolFailure) return error.message;
  if (error is DioException) {
    return error.message ?? error.type.name;
  }
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}
