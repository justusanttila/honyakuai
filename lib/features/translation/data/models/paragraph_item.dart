/// A single translatable paragraph extracted from chapter HTML.
class ParagraphItem {
  /// ID used in the translation API request (e.g. "p0", "p1").
  final String id;

  /// Plain text content stripped of HTML tags.
  final String text;

  const ParagraphItem({required this.id, required this.text});

  Map<String, dynamic> toJson() => {'id': id, 'text': text};

  factory ParagraphItem.fromJson(Map<String, dynamic> json) => ParagraphItem(
        id: json['id'] as String,
        text: json['text'] as String,
      );
}
