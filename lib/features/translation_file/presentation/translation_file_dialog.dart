import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../books/domain/book_structure.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../../books/presentation/book_navigation.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../domain/translation_file.dart';
import '../domain/translation_file_import.dart';

final translationFileImportProvider = Provider<TranslationFileImport>(
  (ref) => TranslationFileImport(
    ref.watch(databaseProvider),
    ref.watch(bookImageStoreProvider),
  ),
);

/// Imports the translation file at [path]. A book that isn't here is made,
/// in series [projectId] or one of its own; for one that is, a preview says
/// what the file would add and asks what to do where both have a
/// translation. Opens the book's page after.
///
/// Takes what outlives the caller: the Import screen closes itself first.
Future<void> importTranslationFile(
  NavigatorState navigator,
  ProviderContainer container,
  Snacks snacks,
  String path, {
  int? projectId,
}) async {
  try {
    final file = await TranslationFile.read(path);
    final import = container.read(translationFileImportProvider);
    final here = await container
        .read(databaseProvider)
        .booksDao
        .getBook(file.bookId);
    if (here == null) {
      final book = await import.create(file, projectId: projectId);
      await BookRoutes.openPageWith(navigator, container, book.id);
      snacks.success('Imported ${file.title}');
      return;
    }
    if (here.downloadState != null) {
      await BookRoutes.openPageWith(navigator, container, here.id);
      snacks.warning(
        'This book is in the cloud. Download it here first, then import the '
        'file again.',
      );
      return;
    }
    bool busy() {
      if (container.read(activeRunProvider)?.bookId != here.id) return false;
      snacks.warning(
        'This book is being translated. Import the file once that is done.',
      );
      return true;
    }

    if (busy()) return;
    final preview = await import.preview(file);
    if (!navigator.mounted) return;
    final choice = await showDialog<MergeChoice>(
      context: navigator.context,
      builder: (_) =>
          TranslationMergeDialog(title: file.title, preview: preview),
    );
    // The queue can have come to this book while the preview was open.
    if (choice == null || busy()) return;
    final result = await import.merge(file, choice);
    if (result.chapters > 0) {
      container.read(bookStructureRevisionProvider.notifier).state++;
    }
    await BookRoutes.openPageWith(navigator, container, here.id);
    snacks.success(
      'Imported ${_count(result.chapters, 'chapter')}, '
      '${_count(result.paragraphs, 'paragraph')} and '
      '${_count(result.terms, 'glossary term')}',
    );
  } on TranslationFileException catch (e) {
    snacks.error('$e');
  } catch (e, st) {
    AppLogger().e(
      'Could not import a translation file',
      error: e,
      stackTrace: st,
    );
    snacks.error('Could not import the translation file: $e');
  } finally {
    // On a phone the picker handed over a copy; it is all stored now.
    await container
        .read(ownBookFilesProvider)
        .removeUnused(container.read(databaseProvider), stored: path);
  }
}

String _count(int n, String what) => '$n $what${n == 1 ? '' : 's'}';

/// What a translation file would do to a book that is already here. Closes
/// with what to do where both have a translation, or null.
class TranslationMergeDialog extends StatefulWidget {
  const TranslationMergeDialog({
    super.key,
    required this.title,
    required this.preview,
  });

  final String title;
  final MergePreview preview;

  @override
  State<TranslationMergeDialog> createState() => _TranslationMergeDialogState();
}

class _TranslationMergeDialogState extends State<TranslationMergeDialog> {
  MergeChoice _choice = MergeChoice.fill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.preview;
    Widget line(String text) =>
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(text));
    Widget folded(String title, List<String> lines, Key key) => ExpansionTile(
      key: key,
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(title, style: theme.textTheme.bodyMedium),
      children: [
        for (final line in lines.take(100))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (lines.length > 100)
          Text(
            'and ${lines.length - 100} more',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
    return AlertDialog(
      title: const Text('Import translation file'),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: theme.textTheme.titleMedium),
            line(
              p.isEmpty
                  ? 'You have this book, and the file has nothing to add.'
                  : 'You have this book. The file has:',
            ),
            if (p.newChapters > 0)
              line('${_count(p.newChapters, 'chapter')} to add'),
            if (p.fills > 0)
              line('${_count(p.fills, 'paragraph')} you haven\'t translated'),
            if (p.differing > 0)
              line(
                '${_count(p.differing, 'paragraph')} translated differently, '
                'in ${_count(p.differingChapters, 'chapter')}',
              ),
            if (p.newTitles > 0)
              line('${_count(p.newTitles, 'title or detail')} you lack'),
            if (p.newTerms > 0)
              line('${_count(p.newTerms, 'glossary term')} to add'),
            if (p.differingTerms > 0)
              line(
                '${_count(p.differingTerms, 'glossary term')} translated '
                'differently, where yours stay',
              ),
            if (p.changedLines.isNotEmpty)
              folded(
                '${_count(p.changedLines.length, 'paragraph')} left out: the '
                'original is different here',
                p.changedLines,
                const Key('merge-changed'),
              ),
            if (p.unplacedChapters.isNotEmpty)
              folded(
                '${_count(p.unplacedChapters.length, 'chapter')} left out: '
                'they don\'t come after the ones you have',
                p.unplacedChapters,
                const Key('merge-unplaced'),
              ),
            if (p.fills + p.differing > 0) ...[
              const SizedBox(height: 12),
              RadioGroup<MergeChoice>(
                groupValue: _choice,
                onChanged: (choice) => setState(() => _choice = choice!),
                child: Column(
                  children: [
                    for (final (choice, title, about) in const [
                      (
                        MergeChoice.fill,
                        'Fill in what is missing',
                        'Paragraphs you have translated stay as they are.',
                      ),
                      (
                        MergeChoice.file,
                        'Use the file\'s translation',
                        'It replaces yours wherever the two differ.',
                      ),
                      (
                        MergeChoice.keep,
                        'Keep my chapters as they are',
                        'Only new chapters, terms and book details are added.',
                      ),
                    ])
                      RadioListTile<MergeChoice>(
                        key: Key('merge-${choice.name}'),
                        contentPadding: EdgeInsets.zero,
                        value: choice,
                        title: Text(title),
                        subtitle: Text(about),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(p.isEmpty ? 'Close' : 'Cancel'),
        ),
        if (!p.isEmpty)
          FilledButton(
            key: const Key('merge-import'),
            onPressed: () => Navigator.of(context).pop(_choice),
            child: const Text('Import'),
          ),
      ],
    );
  }
}
