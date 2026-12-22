/// Mends page HTML that an older version cut in the middle of a tag.
///
/// Web novel chapters too long for one batch used to be cut by length
/// alone, so a part could begin with `p>` or end with `<sp`, and the parts
/// joined again with a line break between them held `<\np>`. A parser reads
/// such halves as the novel's own text. In stored HTML the novel's own
/// angle brackets are always written `&lt;` and `&gt;`, which tells the two
/// apart.
abstract final class CutTags {
  /// The rest of a tag at the start of a part: `p>`, `an>`, `="L12">`.
  static final _head = RegExp(
    r'^\s*/?[\w-]*(?:\s+[\w-]+)?(?:=?"?[\w-]*")?\s*/?>',
  );

  /// The start of a tag at the end of a part: `<`, `</sp`, `<span id="L1`.
  static final _tail = RegExp(
    r'</?(?:[a-zA-Z][\w-]*(?:\s+[\w-]*(?:="?[\w-]*"?)?)?)?\s*$',
  );

  static final _broken = RegExp(r'<[^<>]{0,60}\n[^<>]{0,60}>');
  static final _tag = RegExp(
    r'^</?(?:p|br|span|div|ruby|rb|rt|rp|em|strong|a|b|i)'
    r'(?:\s+[\w-]+="[^"]*")*\s*/?>$',
  );

  /// [html] with the tags that have a line break in them whole again.
  static String join(String html) => html.contains('\n')
      ? html.replaceAllMapped(_broken, (m) {
          final whole = m[0]!.replaceAll('\n', '');
          return _tag.hasMatch(whole) ? whole : m[0]!;
        })
      : html;

  /// [join], and without half a tag at either end.
  static String mend(String html) =>
      join(html).replaceFirst(_head, '').replaceFirst(_tail, '');
}
