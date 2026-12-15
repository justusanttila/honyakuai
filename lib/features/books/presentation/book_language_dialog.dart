import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/book_language_detection.dart';
import '../../../core/language/languages.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';

/// Asks what language [book] is written in and saves the answer. With
/// [unsure], says first that the app could not tell. Returns the chosen
/// code, or null when cancelled.
Future<String?> chooseBookLanguage(
  BuildContext context,
  WidgetRef ref,
  Book book, {
  bool unsure = false,
}) async {
  final db = ref.read(databaseProvider);
  final prefs = ref.read(sharedPreferencesProvider);
  final current = Languages.isKnown(book.language) ? book.language : null;
  final guess = current == null
      ? (await BookLanguageDetection.guess(db, book.id))?.code
      : null;
  if (!context.mounted) return null;
  final chosen = await showDialog<String>(
    context: context,
    builder: (_) => _BookLanguageDialog(
      title: book.translatedTitle?.trim().isNotEmpty == true
          ? book.translatedTitle!.trim()
          : book.title,
      initial: current ?? (Languages.isKnown(guess) ? guess : null),
      unsure: unsure,
    ),
  );
  if (chosen == null) return null;
  await BookLanguageDetection.choose(db, prefs, book.id, chosen);
  return chosen;
}

class _BookLanguageDialog extends StatefulWidget {
  const _BookLanguageDialog({
    required this.title,
    required this.initial,
    required this.unsure,
  });

  final String title;
  final String? initial;
  final bool unsure;

  @override
  State<_BookLanguageDialog> createState() => _BookLanguageDialogState();
}

class _BookLanguageDialogState extends State<_BookLanguageDialog> {
  // Owned here, so it outlives the dialog's closing animation.
  final _filter = TextEditingController();
  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _filter.text.trim().toLowerCase();
    final languages = [
      for (final language in Languages.all)
        if (query.isEmpty ||
            language.$2.toLowerCase().contains(query) ||
            language.$1.toLowerCase() == query)
          language,
    ];
    final small = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: const Text('Book language'),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      content: SizedBox(
        width: 360,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.unsure
                  ? 'The app could not tell what language "${widget.title}" '
                        'is written in. Which is it?'
                  : 'What language is "${widget.title}" written in?',
              style: small,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('book-language-filter'),
              controller: _filter,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search),
                hintText: 'Find a language',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: RadioGroup<String>(
                groupValue: _selected,
                onChanged: (value) => setState(() => _selected = value),
                child: ListView(
                  children: [
                    for (final (code, name) in languages)
                      RadioListTile<String>(
                        key: Key('book-language-$code'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: code,
                        title: Text(name),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('book-language-save'),
          onPressed: _selected == null
              ? null
              : () => Navigator.of(context).pop(_selected),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
