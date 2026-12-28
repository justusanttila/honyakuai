import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../core/utils/platform_files.dart';
import '../glossary_import.dart';
import '../providers/glossary_provider.dart';
import '../../data/models/glossary.dart';
import '../../../../features/translation/presentation/providers/translation_state_provider.dart';
import '../../../../core/presentation/app_snack_bar.dart';

class GlossaryEditorDialog extends HookConsumerWidget {
  const GlossaryEditorDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glossaryEntries = ref.watch(userGlossaryEntriesProvider);
    final projectId = ref.watch(currentProjectIdProvider);
    final projectName = ref
        .watch(projectsProvider)
        .value
        ?.where((p) => p.id == projectId)
        .firstOrNull
        ?.name;
    final filterController = useTextEditingController();
    final filterQuery = useState('');

    final content = SizedBox(
      width: 800,
      height: 600,
      child: Column(
        children: [
          AppBar(
            title: Text(
              projectName == null ? 'Glossary' : 'Glossary · $projectName',
            ),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                icon: const Icon(Icons.upload_file),
                tooltip: 'Import glossary',
                onPressed: () => pickAndImportGlossary(context, ref),
              ),
              IconButton(
                icon: const Icon(Icons.download),
                tooltip: 'Export glossary',
                onPressed: () => _exportGlossary(context, ref),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                tooltip: 'Add Entry',
                onPressed: () => _showAddEntryDialog(context, ref),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: filterController,
              decoration: const InputDecoration(
                hintText: 'Search entries…',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => filterQuery.value = value,
            ),
          ),
          Expanded(
            child: glossaryEntries.when(
              data: (entries) {
                final q = filterQuery.value.trim().toLowerCase();
                final filtered = q.isEmpty
                    ? entries
                    : entries.where((e) {
                        return e.term.toLowerCase().contains(q) ||
                            e.preferredEnglish.toLowerCase().contains(q) ||
                            (e.reading?.toLowerCase().contains(q) ?? false) ||
                            (e.notes?.toLowerCase().contains(q) ?? false);
                      }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      q.isEmpty
                          ? 'No glossary entries yet'
                          : 'No entries match "$q"',
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const Divider(),
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    return ListTile(
                      title: Text(
                        '${entry.term}'
                        '${entry.reading?.isNotEmpty ?? false ? ' (${entry.reading})' : ''}'
                        ' → ${entry.preferredEnglish}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (entry.notes != null)
                            Text('Notes: ${entry.notes}'),
                          if (entry.gender != null)
                            Text(entry.gender == 'male' ? 'Male' : 'Female'),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () =>
                                _showEditEntryDialog(context, ref, entry),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: entry.id != null
                                ? () => _deleteEntry(ref, entry.id!)
                                : null,
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(child: Text('Error: $error')),
            ),
          ),
        ],
      ),
    );

    // A phone has no room for margins around the editor.
    if (MediaQuery.sizeOf(context).width < 600) {
      return Dialog.fullscreen(child: content);
    }
    return Dialog(child: content);
  }

  void _showAddEntryDialog(BuildContext context, WidgetRef ref) {
    _showEntryFormDialog(context, ref, null);
  }

  void _showEditEntryDialog(
    BuildContext context,
    WidgetRef ref,
    GlossaryEntry entry,
  ) {
    _showEntryFormDialog(context, ref, entry);
  }

  void _showEntryFormDialog(
    BuildContext context,
    WidgetRef ref,
    GlossaryEntry? existingEntry,
  ) {
    showDialog(
      context: context,
      builder: (context) => _GlossaryEntryForm(
        existingEntry: existingEntry,
        onSave: (entry) async {
          if (existingEntry?.id != null) {
            await ref
                .read(glossaryManagerProvider.notifier)
                .updateEntry(existingEntry!.id!, entry);
          } else {
            await ref.read(glossaryManagerProvider.notifier).addEntry(entry);
          }
        },
      ),
    );
  }

  void _deleteEntry(WidgetRef ref, int id) {
    ref.read(glossaryManagerProvider.notifier).deleteEntry(id);
  }

  Future<void> _exportGlossary(BuildContext context, WidgetRef ref) async {
    try {
      // Get the translated book title for the filename
      String defaultFilename = 'glossary.yaml';
      try {
        final titleAsync = await ref.read(translatedBookTitleProvider.future);
        if (titleAsync.isNotEmpty && titleAsync != 'translated_book') {
          defaultFilename = safeFileName(
            titleAsync,
            suffix: '_glossary',
            extension: 'yaml',
            fallback: 'glossary',
          );
        }
      } catch (e) {
        // Fall back to default if title fetch fails
      }

      final saved = await saveFileWith(
        fileName: defaultFilename,
        extension: 'yaml',
        write: (path) =>
            ref.read(glossaryManagerProvider.notifier).exportToYaml(path),
      );

      if (saved != null && context.mounted) {
        Snacks.of(context).success('Glossary exported to: $saved');
      }
    } catch (e) {
      if (context.mounted) {
        Snacks.of(context).error('Error exporting glossary: $e');
      }
    }
  }
}

class _GlossaryEntryForm extends HookWidget {
  final GlossaryEntry? existingEntry;
  final Future<void> Function(GlossaryEntry) onSave;

  const _GlossaryEntryForm({this.existingEntry, required this.onSave});

  @override
  Widget build(BuildContext context) {
    final termController = useTextEditingController(
      text: existingEntry?.term ?? '',
    );
    final preferredEnController = useTextEditingController(
      text: existingEntry?.preferredEnglish ?? '',
    );
    final notesController = useTextEditingController(
      text: existingEntry?.notes ?? '',
    );
    final readingController = useTextEditingController(
      text: existingEntry?.reading ?? '',
    );
    final gender = useState(existingEntry?.gender);
    final priorityController = useTextEditingController(
      text: existingEntry?.priority.toString() ?? '0',
    );
    final isLoading = useState(false);

    return AlertDialog(
      title: Text(existingEntry == null ? 'Add Entry' : 'Edit Entry'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: termController,
              decoration: const InputDecoration(
                labelText: 'Term (as written in the book)',
              ),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: preferredEnController,
              decoration: const InputDecoration(labelText: 'Translation*'),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: readingController,
              decoration: const InputDecoration(
                labelText: 'Reading (kana or pronunciation)',
              ),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: gender.value,
              decoration: const InputDecoration(labelText: 'Gender'),
              items: const [
                DropdownMenuItem(
                  value: null,
                  child: Text('Not a person, or unknown'),
                ),
                DropdownMenuItem(value: 'female', child: Text('Female')),
                DropdownMenuItem(value: 'male', child: Text('Male')),
              ],
              onChanged: isLoading.value ? null : (v) => gender.value = v,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 3,
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: priorityController,
              decoration: const InputDecoration(labelText: 'Priority'),
              keyboardType: TextInputType.number,
              enabled: !isLoading.value,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: isLoading.value ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: isLoading.value
              ? null
              : () async {
                  // Validate required fields
                  if (preferredEnController.text.trim().isEmpty) {
                    Snacks.of(context).warning('The translation is required');
                    return;
                  }

                  isLoading.value = true;
                  try {
                    String? orNull(String text) =>
                        text.trim().isEmpty ? null : text.trim();
                    final entry =
                        (existingEntry ??
                                GlossaryEntry(term: '', preferredEnglish: ''))
                            .copyWith(
                              // A space left at the end would match nothing.
                              term: termController.text.trim(),
                              preferredEnglish: preferredEnController.text
                                  .trim(),
                              reading: () => orNull(readingController.text),
                              gender: () => gender.value,
                              notes: () => orNull(notesController.text),
                              priority:
                                  int.tryParse(
                                    priorityController.text.trim(),
                                  ) ??
                                  0,
                            );

                    await onSave(entry);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  } on TermTaken catch (e) {
                    if (context.mounted) Snacks.of(context).warning('$e');
                  } catch (e) {
                    if (context.mounted) {
                      Snacks.of(context).error('Error saving entry: $e');
                    }
                  } finally {
                    if (context.mounted) isLoading.value = false;
                  }
                },
          child: isLoading.value
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
