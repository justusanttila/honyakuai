import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../projects/presentation/project_section.dart';
import 'syosetu_import_dialog.dart';
import 'web_novel_imports_list.dart';

/// The open project with its books, and an Import button that opens the
/// import screen (a web novel by its link, or a book file). Glossary files
/// are imported on the glossary page.
class FileInputSection extends HookConsumerWidget {
  const FileInputSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Card(
      // Phones give the books the width instead of a margin.
      margin: narrow ? EdgeInsets.zero : null,
      child: Padding(
        padding: EdgeInsets.all(narrow ? 12 : 16),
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => showImportDialog(context),
                        icon: const Icon(Icons.download),
                        label: const Text('Import'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('find-novel-button'),
                        onPressed: () => findAndImportNovel(context),
                        icon: const Icon(Icons.travel_explore),
                        label: const Text('Find a novel'),
                      ),
                    ],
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
}
