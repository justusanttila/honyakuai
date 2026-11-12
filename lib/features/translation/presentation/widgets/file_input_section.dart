import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../services/app_logger.dart';
import '../providers/chapter_status_provider.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../core/utils/platform_files.dart';
import 'syosetu_import_dialog.dart';


class FileInputSection extends HookConsumerWidget {
  const FileInputSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inputStyleId = ref.watch(inputStyleIdProvider);
    final epubPath = ref.watch(epubPathProvider);
    final yamlPath = ref.watch(yamlPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);
    final yamlPathValid = ref.watch(yamlPathValidProvider);

    final parser = InputStyleRegistry.findById(inputStyleId);
    final filePickerExtensions = parser?.supportedExtensions
            .map((e) => e.replaceAll('.', ''))
            .toList() ??
        ['epub'];
    final fileLabel = parser != null
        ? 'Select ${parser.displayName} File'
        : 'Select Input File';

    // Auto-import glossary when YAML file is selected
    useEffect(() {
      if (yamlPath != null && yamlPathValid) {
        Future.microtask(() async {
          try {
            await ref
                .read(glossaryManagerProvider.notifier)
                .importFromYaml(yamlPath);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Glossary imported successfully'),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Failed to import glossary: $e'),
                  backgroundColor: Colors.red,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
            AppLogger().w('Failed to import glossary from $yamlPath', error: e);
          }
        });
      }
      return null;
    }, [yamlPath, yamlPathValid]);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Input Files',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            // Input style selector
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Input Format:',
                    style: TextStyle(fontWeight: FontWeight.w500)),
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
                      ref.read(inputStyleIdProvider.notifier).state = value;
                      // Clear the current file path because the format changed.
                      ref.read(epubPathProvider.notifier).state = null;
                      ref.read(epubPathValidProvider.notifier).state = true;
                    }
                  },
                ),
                Tooltip(
                  message: 'Download every episode of a Syosetu novel '
                      'from its link and use it as the input',
                  child: OutlinedButton.icon(
                    onPressed: () => showSyosetuImportDialog(context),
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('Import from Syosetu'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Input File Picker
            ListTile(
              leading: const Icon(Icons.book),
              title: Text(
                epubPath == null ? fileLabel : _getFileName(epubPath),
                style: TextStyle(
                  color: epubPath != null && !epubPathValid ? Colors.red : null,
                ),
              ),
              subtitle: epubPath != null
                  ? Text(
                      epubPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: !epubPathValid ? Colors.red : null,
                      ),
                    )
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (epubPath != null)
                    IconButton(
                      icon: const Icon(Icons.delete),
                      onPressed: () async {
                        await _deleteEpubData(ref);
                      },
                    ),
                  const Icon(Icons.folder_open),
                ],
              ),
              onTap: () async {
                final path = await _pick(
                  context,
                  filePickerExtensions,
                  keepIn: 'books',
                );
                if (path != null) {
                  ref.read(epubPathProvider.notifier).state = path;
                  ref.read(epubPathValidProvider.notifier).state = true;
                }
              },
            ),
            const Divider(),

            // YAML File Picker (Optional)
            ListTile(
              leading: const Icon(Icons.description),
              title: Text(
                yamlPath == null
                    ? 'Select Glossary YAML (Optional)'
                    : _getFileName(yamlPath),
                style: TextStyle(
                  color: yamlPath != null && !yamlPathValid ? Colors.red : null,
                ),
              ),
              subtitle: yamlPath != null
                  ? Text(
                      yamlPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: !yamlPathValid ? Colors.red : null,
                      ),
                    )
                  : const Text('Load existing glossary'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (yamlPath != null)
                    IconButton(
                      icon: const Icon(Icons.delete),
                      onPressed: () => _deleteYamlData(ref),
                    ),
                  const Icon(Icons.folder_open),
                ],
              ),
              onTap: () async {
                final path = await _pick(
                  context,
                  const ['yaml', 'yml'],
                  keepIn: 'glossaries',
                );
                if (path != null) {
                  ref.read(yamlPathProvider.notifier).state = path;
                  ref.read(yamlPathValidProvider.notifier).state = true;
                  // Glossary import will be triggered by the useEffect hook above
                }
              },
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
      return null;
    }
  }

  Future<void> _deleteEpubData(WidgetRef ref) async {
    final epubPath = ref.read(epubPathProvider);
    if (epubPath != null) {
      // Keep database alive during the operation to prevent isolate issues
      ref.read(databaseProvider);
      try {
        final bookId = bookIdForPath(epubPath);
        try {
          await ref.read(translationRepositoryProvider).deleteBook(bookId);
        } catch (e) {
          if (_isClosedDatabaseError(e)) {
            AppLogger().w(
              'Database appears closed while deleting book, refreshing provider and retrying once',
            );
            ref.invalidate(translationRepositoryProvider);
            ref.invalidate(databaseProvider);
            ref.read(databaseProvider);
            ref.read(translationRepositoryProvider);
            await ref.read(translationRepositoryProvider).deleteBook(bookId);
          } else {
            rethrow;
          }
        }

        await ref.read(settingsServiceProvider).clearEpubPath();
        await ref.read(settingsServiceProvider).clearYamlPath();
        ref.read(epubPathProvider.notifier).state = null;
        ref.read(yamlPathProvider.notifier).state = null;
        ref.read(epubPathValidProvider.notifier).state = true;
        ref.read(yamlPathValidProvider.notifier).state = true;

        // Invalidate chapter status providers
        ref.invalidate(translatedChaptersProvider(bookId));
        ref.invalidate(translatedBatchesProvider(bookId));

        // Only cancel an active run, and defer to post-frame so we do not
        // notify sibling widgets while the current build is still running.
        if (ref.read(isTranslatingProvider)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ref.context.mounted) {
              ref.read(translationStateProvider.notifier).cancelTranslation();
            }
          });
        }

        if (ref.context.mounted) {
          ScaffoldMessenger.of(ref.context).showSnackBar(
            const SnackBar(content: Text('Book data deleted successfully')),
          );
        }
      } catch (e) {
        AppLogger().e('Error deleting book data: $e');
        if (ref.context.mounted) {
          ScaffoldMessenger.of(ref.context).showSnackBar(
            SnackBar(content: Text('Error deleting book data: $e')),
          );
        }
        return;
      }
    }
  }

  Future<void> _deleteYamlData(WidgetRef ref) async {
    // Keep database alive during the operation to prevent isolate issues
    ref.read(databaseProvider);
    await ref.read(glossaryDaoProvider).deleteAllUserEntries();
    await ref.read(settingsServiceProvider).clearYamlPath();
    ref.read(yamlPathProvider.notifier).state = null;
    ref.read(yamlPathValidProvider.notifier).state = true;

    if (ref.context.mounted) {
      ScaffoldMessenger.of(ref.context).showSnackBar(
        const SnackBar(content: Text('Glossary data deleted successfully')),
      );
    }
  }

  String _getFileName(String path) {
    return path.split(Platform.isWindows ? '\\' : '/').last;
  }

  bool _isClosedDatabaseError(Object error) {
    final text = error.toString();
    return text.contains('Can\'t re-open a database after closing it') ||
        text.contains('database is closed');
  }
}
