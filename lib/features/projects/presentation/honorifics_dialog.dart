import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/book_languages.dart';
import '../../../core/language/honorifics.dart';
import '../../../core/language/languages.dart';
import '../../../core/providers/database_provider.dart';

/// Whether [books] have one in a language with honorifics to keep or drop.
/// A book whose language isn't known yet counts as Japanese, as it does
/// when it is translated.
bool haveHonorifics(Iterable<Book> books) => books.any(
  (book) => languagesOf(book, Languages.english).source.hasHonorifics,
);

/// [series]' choice as its settings show it.
String honorificsSummary(Project series) =>
    switch (Honorifics.stored(series.honorifics)) {
      null => '${Honorifics.byDefault.label} (from Settings)',
      final own => own.label,
    };

/// Asks whether [series]' translations keep honorifics, and saves the
/// answer. What is translated already stays as it is.
Future<void> chooseHonorifics(
  BuildContext context,
  WidgetRef ref,
  Project series,
) async {
  final db = ref.read(databaseProvider);
  final own = Honorifics.stored(series.honorifics);
  // Wrapped, so that "as in Settings" isn't taken for closing the dialog.
  final chosen = await showDialog<({Honorifics? choice})>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Honorifics'),
      children: [
        for (final (choice, title, example) in [
          (
            null,
            'As in Settings',
            '${Honorifics.byDefault.label}: ${Honorifics.byDefault.example}',
          ),
          for (final h in Honorifics.values) (h, h.label, h.example),
        ])
          ListTile(
            key: Key('honorifics-${choice?.name ?? 'default'}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            title: Text(title),
            subtitle: Text(example),
            trailing: choice == own ? const Icon(Icons.check) : null,
            selected: choice == own,
            onTap: () => Navigator.of(context).pop((choice: choice)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          child: Text(
            'For what is translated from now on, in every book of the '
            'series. Chapters already translated stay as they are.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
  if (chosen == null) return;
  await db.projectsDao.setHonorifics(series.id, chosen.choice?.name);
}
