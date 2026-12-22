part of 'translation_orchestrator.dart';

/// Adds the terms the model named with a translation to the glossary:
/// [glossary], the list the whole run shares, and the stored one.
///
/// A term already known keeps its English (it may be one typed by hand, and
/// the text so far uses it); the model may only add what is missing: notes,
/// a reading, a gender. A failure here loses terms, not the translation, so
/// it is only logged.
Future<void> _takeGlossaryEntries(
  RequestOutput output,
  List<GlossaryEntry> glossary,
  GlossaryManager manager, {
  int? projectId,
}) async {
  final incoming = <String, GlossaryEntry>{};
  for (final entry in output.glossaryEntries) {
    if (entry.term.trim().isEmpty) continue;
    final other = incoming[entry.term];
    if (other == null || _saysMore(entry, than: other)) {
      incoming[entry.term] = entry;
    }
  }
  try {
    final readings = _readingsIn(output.request);
    var saved = 0;
    Future<void> update(int at, GlossaryEntry entry) async {
      await manager.updateEntry(entry.id!, entry);
      glossary[at] = entry;
      saved++;
    }

    // The author's own readings beat the model's guess.
    for (final (i, entry) in glossary.indexed.toList()) {
      if (entry.isSystem || entry.id == null || _hasText(entry.reading)) {
        continue;
      }
      final reading = _readingOf(entry.term, readings);
      if (reading != null) {
        await update(i, entry.copyWith(reading: () => reading));
      }
    }

    for (var entry in incoming.values) {
      final reading = _readingOf(entry.term, readings);
      if (reading != null) entry = entry.copyWith(reading: () => reading);

      final at = glossary.indexWhere((e) => e.term == entry.term);
      if (at >= 0) {
        final known = glossary[at];
        if (_hasText(entry.preferredEnglish) &&
            _plain(known.preferredEnglish) != _plain(entry.preferredEnglish)) {
          AppLogger().i(
            'Glossary: kept "${known.term}" → "${known.preferredEnglish}"; '
            'the model suggested "${entry.preferredEnglish}".',
          );
        }
        final merged = _filled(known, from: entry);
        if (merged != null && known.id != null && !known.isSystem) {
          await update(at, merged);
        }
        continue;
      }

      // A partial name whose English a full ・-name already gives (野中 while
      // 野中・柚希 is "Yuzuki Nonaka") needs no entry.
      if (GlossaryNames.isCovered(entry.term, glossary)) continue;

      // A full ・-name takes the place of the partial one there is (野中・柚希
      // while 野中 is known), when it keeps the partial's English: otherwise
      // the model would rename a name already in use.
      final partial = GlossaryNames.partialToUpgrade(entry.term, glossary);
      if (partial != null &&
          partial.id != null &&
          _plain(
            entry.preferredEnglish,
          ).contains(_plain(partial.preferredEnglish))) {
        final upgraded = partial.copyWith(
          term: entry.term,
          preferredEnglish: entry.preferredEnglish,
          // The partial's reading is of only a part of the name.
          reading: () => entry.reading,
          gender: () => partial.gender ?? entry.gender,
          notes: () => _mergedNotes(partial.notes, entry.notes),
          priority: partial.priority > entry.priority
              ? partial.priority
              : entry.priority,
        );
        await update(
          glossary.indexWhere((e) => e.term == partial.term),
          upgraded,
        );
        continue;
      }

      final id = await manager.addEntry(entry, projectId: projectId);
      // With its id, so a later batch can add what it learns to it.
      glossary.add(entry.copyWith(id: id));
      saved++;
    }
    if (saved > 0) AppLogger().i('Added or filled $saved glossary entries');
  } catch (e) {
    AppLogger().e('Failed to save the glossary entries', error: e);
  }
}

bool _hasText(String? value) => (value ?? '').trim().isNotEmpty;

String _plain(String? value) => (value ?? '').trim().toLowerCase();

/// [known] with what it lacks taken from [from], or null when that is
/// nothing.
GlossaryEntry? _filled(GlossaryEntry known, {required GlossaryEntry from}) {
  final notes = _mergedNotes(known.notes, from.notes);
  final reading = _hasText(known.reading) ? known.reading : from.reading;
  final gender = known.gender ?? from.gender;
  if (_plain(notes) == _plain(known.notes) &&
      reading == known.reading &&
      gender == known.gender) {
    return null;
  }
  return known.copyWith(
    notes: () => notes,
    reading: () => reading,
    gender: () => gender,
  );
}

String? _mergedNotes(String? known, String? added) {
  final old = known?.trim() ?? '';
  final more = added?.trim() ?? '';
  if (more.isEmpty) return old.isEmpty ? null : old;
  if (old.isEmpty) return more;
  if (_plain(old).contains(_plain(more))) return old;
  if (_plain(more).contains(_plain(old))) return more;
  return '$old; $more';
}

bool _saysMore(GlossaryEntry entry, {required GlossaryEntry than}) =>
    (_hasText(entry.preferredEnglish) &&
        _plain(entry.preferredEnglish) != _plain(than.preferredEnglish)) ||
    _plain(entry.notes).length > _plain(than.notes).length;

/// How the text asked for says its words are pronounced.
Map<String, String> _readingsIn(TranslationRequest request) => {
  for (final p in request.paragraphs)
    for (final (:base, :reading) in Furigana.pairs(p.annotatedSource))
      if (Furigana.isPronunciation(base, reading)) base: reading,
};

/// The reading of [term] from [readings]: its own, or that of each of the
/// names in it.
String? _readingOf(String term, Map<String, String> readings) {
  if (readings.isEmpty) return null;
  final whole = readings[term];
  if (whole != null) return whole;
  final parts = GlossaryNames.partsOf(term);
  if (parts.length < 2) return null;
  final found = [for (final part in parts) ?readings[part]];
  return found.length == parts.length ? found.join('・') : null;
}
