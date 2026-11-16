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

/// The open project with its books, and the ways to add a book to it.
/// Glossary files are imported on the glossary page.
class FileInputSection extends HookConsumerWidget {
  const FileInputSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inputStyleId = ref.watch(inputStyleIdProvider);

    final parser = InputStyleRegistry.findById(inputStyleId);
    final filePickerExtensions =
        parser?.supportedExtensions
            .map((e) => e.replaceAll('.', ''))
            .toList() ??
        ['epub'];
    final fileLabel = parser != null
        ? 'Add ${parser.displayName} file'
        : 'Add a book file';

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
                  Tooltip(
                    message:
                        'Download a novel from Syosetu or Kakuyomu '
                        'from its link and add it to this project',
                    child: OutlinedButton.icon(
                      onPressed: () => showSyosetuImportDialog(context),
                      icon: const Icon(Icons.cloud_download_outlined),
                      label: const Text('Import web novel'),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Input style selector
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Input Format:',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      DropdownButton<String>(
                        value: inputStyleId,
                        items: InputStyleRegistry.all.map((p) {
                          return DropdownMenuItem<String>(
                            value: p.id,
                            child: Text(p.displayName),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            ref.read(inputStyleIdProvider.notifier).state =
                                value;
                          }
                        },
                      ),
                    ],
                  ),

                  // Input File Picker
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.add),
                    title: Text(fileLabel),
                    subtitle: const Text('Adds a book to this project'),
                    trailing: const Icon(Icons.folder_open),
                    onTap: () async {
                      final path = await _pick(
                        context,
                        filePickerExtensions,
                        keepIn: 'books',
                      );
                      if (path != null && context.mounted) {
                        await _addBook(context, ref, path);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
