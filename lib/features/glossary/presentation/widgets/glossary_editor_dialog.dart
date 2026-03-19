import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/glossary_provider.dart';
import '../../data/models/glossary.dart';
import '../../../../features/translation/presentation/providers/translation_state_provider.dart';

class GlossaryEditorDialog extends HookConsumerWidget {
  const GlossaryEditorDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glossaryEntries = ref.watch(userGlossaryEntriesProvider);

    return Dialog(
      child: SizedBox(
        width: 800,
        height: 600,
        child: Column(
          children: [
            AppBar(
              title: const Text('Glossary Editor'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.download),
                  tooltip: 'Export Glossary',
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
            Expanded(
              child: glossaryEntries.when(
                data: (entries) {
                  if (entries.isEmpty) {
                    return const Center(
                      child: Text('No glossary entries yet'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: entries.length,
                    separatorBuilder: (context, index) => const Divider(),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return ListTile(
                        title: Text(
                          '${entry.term} → ${entry.preferredEnglish}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (entry.reading != null)
                              Text('Reading: ${entry.reading}'),
                            if (entry.partOfSpeech != null)
                              Text('POS: ${entry.partOfSpeech}'),
                            if (entry.notes != null)
                              Text('Notes: ${entry.notes}'),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit),
                              onPressed: () => _showEditEntryDialog(
                                context,
                                ref,
                                entry,
                              ),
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
                error: (error, stack) => Center(
                  child: Text('Error: $error'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddEntryDialog(BuildContext context, WidgetRef ref) {
    _showEntryFormDialog(context, ref, null);
  }

  void _showEditEntryDialog(
    BuildContext context,
    WidgetRef ref,
    dynamic entry,
  ) {
    _showEntryFormDialog(context, ref, entry);
  }

  void _showEntryFormDialog(
    BuildContext context,
    WidgetRef ref,
    dynamic existingEntry,
  ) {
    showDialog(
      context: context,
      builder: (context) => _GlossaryEntryForm(
        existingEntry: existingEntry,
        onSave: (entry) async {
          try {
            if (existingEntry != null && existingEntry.id != null) {
              await ref.read(glossaryManagerProvider.notifier).updateEntry(
                    existingEntry.id!,
                    entry,
                  );
            } else {
              await ref.read(glossaryManagerProvider.notifier).addEntry(entry);
            }
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Error saving entry: $e')),
              );
            }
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
          // Sanitize title for use as filename (remove invalid characters)
          final sanitized = titleAsync.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
          defaultFilename = '${sanitized}_glossary.yaml';
        }
      } catch (e) {
        // Fall back to default if title fetch fails
      }

      final result = await FilePicker.platform.saveFile(
        type: FileType.custom,
        allowedExtensions: ['yaml'],
        fileName: defaultFilename,
      );

      if (result != null) {
        // Show loading indicator
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Exporting glossary...')),
          );
        }

        // Export glossary to the selected path
        await ref
            .read(glossaryManagerProvider.notifier)
            .exportToYaml(result);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Glossary exported to: $result')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error exporting glossary: $e')),
        );
      }
    }
  }
}

class _GlossaryEntryForm extends HookWidget {
  final dynamic existingEntry;
  final Future<void> Function(GlossaryEntry) onSave;

  const _GlossaryEntryForm({
    this.existingEntry,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final termController = useTextEditingController(
      text: existingEntry?.term ?? '',
    );
    final preferredEnController = useTextEditingController(
      text: existingEntry?.preferredEnglish ?? '',
    );
    final readingController = useTextEditingController(
      text: existingEntry?.reading ?? '',
    );
    final posController = useTextEditingController(
      text: existingEntry?.partOfSpeech ?? '',
    );
    final notesController = useTextEditingController(
      text: existingEntry?.notes ?? '',
    );
    final priorityController = useTextEditingController(
      text: existingEntry?.priority?.toString() ?? '0',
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
              decoration: const InputDecoration(labelText: 'Term (Japanese)'),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: preferredEnController,
              decoration:
                  const InputDecoration(labelText: 'Preferred English*'),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: readingController,
              decoration: const InputDecoration(labelText: 'Reading'),
              enabled: !isLoading.value,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: posController,
              decoration: const InputDecoration(labelText: 'Part of Speech'),
              enabled: !isLoading.value,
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
                  if (preferredEnController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content:
                              Text('Preferred English is required')),
                    );
                    return;
                  }

                  isLoading.value = true;
                  try {
                    final entry = GlossaryEntry(
                      term: termController.text,
                      preferredEnglish: preferredEnController.text,
                      reading: readingController.text.isEmpty
                          ? null
                          : readingController.text,
                      partOfSpeech:
                          posController.text.isEmpty ? null : posController.text,
                      notes: notesController.text.isEmpty
                          ? null
                          : notesController.text,
                      priority: int.tryParse(priorityController.text) ?? 0,
                      updatedAt: DateTime.now(),
                    );

                    await onSave(entry);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('Error saving entry: $e')),
                      );
                    }
                  } finally {
                    isLoading.value = false;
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
