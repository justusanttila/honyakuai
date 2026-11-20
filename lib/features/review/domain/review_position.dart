/// Where the user is in the Review tab: the open batch, the paragraphs on
/// screen and the one they picked. Sent with each assistant message so
/// "this chapter" or "here" means something to the model.
class ReviewPosition {
  const ReviewPosition({
    required this.batchIndex,
    required this.label,
    this.paragraphCount = 0,
    this.firstVisible,
    this.lastVisible,
    this.selected,
  });

  final int batchIndex;

  /// The batch as the Review tab names it, with its chapter titles.
  final String label;
  final int paragraphCount;

  /// Aliases of the first and last paragraph on screen.
  final String? firstVisible;
  final String? lastVisible;

  /// The paragraph marked or being edited, if any.
  final String? selected;

  static const tag = '[Open in Review:';

  /// One line put before the user's message.
  String describe() {
    final parts = <String>['$tag $label'];
    if (paragraphCount == 0) {
      parts.add('not translated yet');
    } else if (firstVisible != null) {
      parts.add(
        firstVisible == lastVisible || lastVisible == null
            ? 'on screen $firstVisible of $paragraphCount paragraphs'
            : 'on screen $firstVisible–$lastVisible of $paragraphCount '
                  'paragraphs',
      );
    } else {
      parts.add('$paragraphCount paragraphs');
    }
    if (selected != null) parts.add('selected $selected');
    return '${parts.join('; ')}.]';
  }

  /// [text] without a leading position line, for showing stored messages.
  static String strip(String text) {
    if (!text.startsWith(tag)) return text;
    final end = text.indexOf('\n');
    return end < 0 ? '' : text.substring(end + 1);
  }

  @override
  bool operator ==(Object other) =>
      other is ReviewPosition &&
      other.batchIndex == batchIndex &&
      other.label == label &&
      other.paragraphCount == paragraphCount &&
      other.firstVisible == firstVisible &&
      other.lastVisible == lastVisible &&
      other.selected == selected;

  @override
  int get hashCode => Object.hash(
    batchIndex,
    label,
    paragraphCount,
    firstVisible,
    lastVisible,
    selected,
  );
}
