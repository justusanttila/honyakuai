/// What a translation from Japanese or Korean does with -san, -chan, -nim
/// and the like: keeps them after the name, or leaves them out and lets the
/// wording carry what they say.
///
/// Chosen per series (`projects.honorifics`), since a reader wants one book
/// like the next; a series without a choice goes by the one in Settings.
enum Honorifics {
  keep('Keep', 'Maria-chan, onii-san'),
  drop('Drop', 'Maria, big brother');

  const Honorifics(this.label, this.example);

  final String label;
  final String example;

  /// The choice in Settings (`honorificsDefaultProvider` keeps it), for
  /// every series that has none of its own.
  static Honorifics byDefault = keep;

  /// The choice stored as [name], or null when that is none.
  static Honorifics? stored(String? name) =>
      values.where((h) => h.name == name).firstOrNull;

  /// What a series whose own choice is stored as [name] does.
  static Honorifics of(String? name) => stored(name) ?? byDefault;
}
