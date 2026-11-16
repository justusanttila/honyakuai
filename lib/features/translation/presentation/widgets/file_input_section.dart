import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../services/app_logger.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../../projects/presentation/project_section.dart';
import '../../../../core/utils/platform_files.dart';
import 'syosetu_import_dialog.dart';
import 'web_novel_imports_list.dart';

/// The open project with its books, and an "Add book" button that asks
/// for a web novel link or a file. Glossary files are imported on the
/// glossary page.
class FileInputSection extends HookConsumerWidget {
  const FileInputSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Project',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ProjectSection(
              addBooks: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddBook(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Add book'),
                  ),
                  const WebNovelImportsList(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Asks how to add a book: a web novel from its link, or a file.
  Future<void> _showAddBook(BuildContext context, WidgetRef ref) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => const _AddBookDialog(),
    );
    if (!context.mounted) return;
    if (choice == 'web') {
      await showSyosetuImportDialog(context);
    } else if (choice == 'file') {
      final parser = InputStyleRegistry.findById(ref.read(inputStyleIdProvider));
      final extensions =
          parser?.supportedExtensions
              .map((e) => e.replaceAll('.', ''))
              .toList() ??
          ['epub'];
      final path = await _pick(context, extensions, keepIn: 'books');
      if (path != null && context.mounted) {
        await _addBook(context, ref, path);
      }
    }
  }

  /// Picks a file, saying so when it is of the wrong kind (phones can't
  /// filter the picker by extension).
  Future<String?> _pick(
    BuildContext context,
    List<String> extensions, {
    required String keepIn,
  }) async {
    try {
      return await pickFileWithExtensions(extensions, keepIn: keepIn);
    } on WrongFileTypeException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return null;
    }
  }

  /// Adds the picked file to the open project. A file that is already a
  /// book of another project opens there instead, so its translation is
  /// never split over two glossaries.
  Future<void> _addBook(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    final controller = ref.read(projectControllerProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.addFile(path);
    } on BookInOtherProjectException catch (e) {
      await controller.select(e.book.projectId!);
      await controller.openBook(e.book);
      messenger.showSnackBar(
        SnackBar(content: Text('$e It is open there now.')),
      );
    } catch (e) {
      AppLogger().e('Error adding book $path: $e');
      messenger.showSnackBar(
        SnackBar(content: Text('Could not add the book: $e')),
      );
    }
  }
}

/// The ways to add a book: pops 'web' or 'file'. The input format chosen
/// here decides which files can be picked.
class _AddBookDialog extends ConsumerWidget {
  const _AddBookDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inputStyleId = ref.watch(inputStyleIdProvider);
    final parser = InputStyleRegistry.findById(inputStyleId);
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Add a book'),
      contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: const Text('Import web novel'),
              subtitle: const Text(
                'Download a novel from Syosetu or Kakuyomu by its link. '
                'It runs in the background.',
              ),
              onTap: () => Navigator.of(context).pop('web'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: Text(
                parser != null
                    ? 'Add ${parser.displayName} file'
                    : 'Add a book file',
              ),
              subtitle: const Text('Pick a book file on this device'),
              onTap: () => Navigator.of(context).pop('file'),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 72, right: 16),
              child: Row(
                children: [
                  Text('Format', style: theme.textTheme.bodyMedium),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: inputStyleId,
                    items: [
                      for (final p in InputStyleRegistry.all)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(p.displayName),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        ref.read(inputStyleIdProvider.notifier).state = value;
                      }
                    },
                  ),
                ],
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
      ],
    );
  }
}
