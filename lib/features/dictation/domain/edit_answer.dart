/// What the reader said, or pressed, to a change that was read to them.
class EditAnswer {
  const EditAnswer.approve() : approves = true, reason = null;
  const EditAnswer.reject([this.reason]) : approves = false;

  final bool approves;

  /// What they said after "reject", for the AI to try again with.
  final String? reason;

  /// The answer in [heard], or null when it is neither. "Approve" has to
  /// stand alone: with more words around it, it may be a remark or half of
  /// "don't approve", and nothing may change by mistake.
  static EditAnswer? of(String heard) {
    final match = _said.firstMatch(heard.trim());
    if (match == null) return null;
    final rest = heard.trim().substring(match.end).trim();
    final more = !_nothingMore.hasMatch(rest);
    if (match[1]!.toLowerCase().startsWith('re')) {
      if (_approve.hasMatch(rest)) return null;
      return EditAnswer.reject(more ? rest : null);
    }
    if (more || _no.hasMatch(match[0]!)) return null;
    return const EditAnswer.approve();
  }

  /// The model on the device can take a lone "approve" for "a proof". Two
  /// words are heard far better, so the voice asks for "approve it".
  static final _said = RegExp(
    r'^(?:(?:um+|uh+|ok|okay|yes|yeah|no|please|i)\b[\s,.!…]*)*'
    r'(approv(?:ed?|es|ing)|a[\s-]?proo?[vf]e?|reject(?:ed|s)?)\b[\s,.!?:;…-]*',
    caseSensitive: false,
  );
  static final _nothingMore = RegExp(
    r'^(?:(?:it|that|this|the|change|edit|please|approved?|rejected|reject)\b'
    r'[\s,.!?…]*)*$',
    caseSensitive: false,
  );
  static final _no = RegExp(r'\bno\b', caseSensitive: false);
  static final _approve = RegExp(r'\bapprove', caseSensitive: false);
}
