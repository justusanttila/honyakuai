import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../translation/presentation/widgets/novel_search_page.dart'
    show askLibraryChat;
import '../domain/shelves.dart';
import 'book_screen.dart' show confirmDelete;
import 'library_screen.dart' show askName;

/// The library's row of shelves: All, then each shelf. Tapping one shows
/// only the series on it; a long press (or right click) renames or deletes
/// it. The chips after them make a new shelf and ask the library chat to
/// sort the books.
class ShelfBar extends ConsumerWidget {
  const ShelfBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelves = ref.watch(shelvesProvider).value ?? const <Shelf>[];
    final shown = ref.watch(shownShelfProvider);
    final byShelf =
        ref.watch(seriesByShelfProvider).value ?? const <int, Set<int>>{};
    final notifier = ref.read(libraryShelfProvider.notifier);
    return SingleChildScrollView(
      key: const Key('shelf-bar'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          ChoiceChip(
            key: const Key('shelf-all'),
            label: const Text('All'),
            selected: shown == null,
            onSelected: (_) => notifier.show(null),
          ),
          for (final shelf in shelves) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onLongPress: () => _shelfMenu(context, ref, shelf),
              onSecondaryTap: () => _shelfMenu(context, ref, shelf),
              child: ChoiceChip(
                key: Key('shelf-${shelf.id}'),
                label: Text(
                  '${shelf.name} · ${byShelf[shelf.id]?.length ?? 0}',
                ),
                selected: shown?.id == shelf.id,
                onSelected: (_) =>
                    notifier.show(shown?.id == shelf.id ? null : shelf.id),
              ),
            ),
          ],
          const SizedBox(width: 8),
          ActionChip(
            key: const Key('shelf-new'),
            avatar: const Icon(Icons.add, size: 18),
            label: Text(shelves.isEmpty ? 'New shelf' : 'Shelf'),
            tooltip: 'New shelf',
            onPressed: () async {
              final id = await newShelf(context, ref);
              if (id != null) notifier.show(id);
            },
          ),
          const SizedBox(width: 8),
          ActionChip(
            key: const Key('shelf-sort-ai'),
            avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('Sort with AI'),
            tooltip: 'Ask the library chat to sort your books onto shelves',
            onPressed: () =>
                askLibraryChat(context, ref, 'Sort my library onto shelves'),
          ),
        ],
      ),
    );
  }

  Future<void> _shelfMenu(
    BuildContext context,
    WidgetRef ref,
    Shelf shelf,
  ) async {
    final dao = ref.read(databaseProvider).shelvesDao;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                shelf.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              key: const Key('shelf-rename'),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Rename shelf…'),
              onTap: () => Navigator.of(context).pop('rename'),
            ),
            ListTile(
              key: const Key('shelf-left'),
              leading: const Icon(Icons.arrow_back),
              title: const Text('Move left'),
              onTap: () => Navigator.of(context).pop('left'),
            ),
            ListTile(
              key: const Key('shelf-right'),
              leading: const Icon(Icons.arrow_forward),
              title: const Text('Move right'),
              onTap: () => Navigator.of(context).pop('right'),
            ),
            ListTile(
              key: const Key('shelf-delete'),
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete shelf…'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'rename':
        final name = await askName(
          context,
          title: 'Rename shelf',
          initial: shelf.name,
        );
        if (name != null) await dao.renameShelf(shelf.id, name);
      case 'left' || 'right':
        final ids = [for (final s in await dao.getShelves()) s.id];
        final at = ids.indexOf(shelf.id);
        final to = action == 'left' ? at - 1 : at + 1;
        if (at < 0 || to < 0 || to >= ids.length) return;
        ids
          ..removeAt(at)
          ..insert(to, shelf.id);
        await dao.reorder(ids);
      case 'delete':
        final ok = await confirmDelete(
          context,
          title: 'Delete the shelf "${shelf.name}"?',
          message: 'The books on it stay in the library; only the shelf goes.',
        );
        if (!ok) return;
        if (ref.read(libraryShelfProvider) == shelf.id) {
          ref.read(libraryShelfProvider.notifier).show(null);
        }
        await dao.deleteShelf(shelf.id);
    }
  }
}

/// Asks for a new shelf's name and makes it. Returns its id.
Future<int?> newShelf(BuildContext context, WidgetRef ref) async {
  final existing = {
    for (final s in ref.read(shelvesProvider).value ?? const <Shelf>[])
      s.name.toLowerCase(),
  };
  final suggestions = [
    for (final name in suggestedShelfNames)
      if (!existing.contains(name.toLowerCase())) name,
  ];
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NewShelfDialog(suggestions: suggestions),
  );
  final trimmed = name?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return ref.read(databaseProvider).shelvesDao.createShelf(trimmed);
}

class _NewShelfDialog extends StatefulWidget {
  const _NewShelfDialog({required this.suggestions});

  final List<String> suggestions;

  @override
  State<_NewShelfDialog> createState() => _NewShelfDialogState();
}

class _NewShelfDialogState extends State<_NewShelfDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New shelf'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('shelf-name-field'),
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
          if (widget.suggestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final name in widget.suggestions)
                  ActionChip(
                    label: Text(name),
                    onPressed: () => Navigator.of(context).pop(name),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('shelf-create'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Create'),
        ),
      ],
    );
  }
}

/// Lets the user choose the shelves series [projectId] is on, named
/// [title] (the book's title for a series of one book), and make new ones.
Future<void> showShelvesDialog(
  BuildContext context,
  WidgetRef ref, {
  required int projectId,
  required String title,
}) async {
  final dao = ref.read(databaseProvider).shelvesDao;
  final chosen = await dao.shelvesOf(projectId);
  if (!context.mounted) return;
  final result = await showDialog<Set<int>>(
    context: context,
    builder: (_) => _ShelvesDialog(title: title, initial: chosen),
  );
  if (result != null) await dao.setShelves(projectId, result);
}

class _ShelvesDialog extends ConsumerStatefulWidget {
  const _ShelvesDialog({required this.title, required this.initial});

  final String title;
  final Set<int> initial;

  @override
  ConsumerState<_ShelvesDialog> createState() => _ShelvesDialogState();
}

class _ShelvesDialogState extends ConsumerState<_ShelvesDialog> {
  late final Set<int> _chosen = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final shelves = ref.watch(shelvesProvider).value ?? const <Shelf>[];
    return AlertDialog(
      title: const Text('Shelves'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                widget.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final shelf in shelves)
                    CheckboxListTile(
                      key: Key('shelf-check-${shelf.id}'),
                      value: _chosen.contains(shelf.id),
                      title: Text(shelf.name),
                      onChanged: (on) => setState(
                        () => on == true
                            ? _chosen.add(shelf.id)
                            : _chosen.remove(shelf.id),
                      ),
                    ),
                  ListTile(
                    key: const Key('shelves-new'),
                    leading: const Icon(Icons.add),
                    title: const Text('New shelf…'),
                    onTap: () async {
                      final id = await newShelf(context, ref);
                      if (id != null && mounted) {
                        setState(() => _chosen.add(id));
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
        FilledButton(
          key: const Key('shelves-save'),
          onPressed: () => Navigator.of(context).pop(_chosen),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
