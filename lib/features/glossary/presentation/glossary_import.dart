import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/providers/project_provider.dart';
import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import 'providers/glossary_provider.dart';

/// Lets the user pick a glossary YAML file and adds its terms to the open
/// project's glossary, saying in a snack bar how many were new.
Future<void> pickAndImportGlossary(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final String? yamlPath;
  try {
    yamlPath = await pickFileWithExtensions(const [
      'yaml',
      'yml',
    ], keepIn: 'glossaries');
  } on WrongFileTypeException catch (e) {
    // Phones can't filter the picker by extension.
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  if (yamlPath == null) return;

  final before = ref.read(userGlossaryEntriesProvider).valueOrNull?.length ?? 0;
  await ref.read(glossaryManagerProvider.notifier).importFromYaml(yamlPath);
  final failure = ref.read(glossaryManagerProvider).error;
  if (failure != null) {
    AppLogger().w('Failed to import glossary from $yamlPath', error: failure);
    messenger.showSnackBar(
      SnackBar(
        content: Text('Failed to import glossary: $failure'),
        backgroundColor: Colors.red,
      ),
    );
    return;
  }
  final projectId = ref.read(currentProjectIdProvider);
  final after =
      (await ref
              .read(glossaryRepositoryProvider)
              .fetchGlossary(projectId: projectId))
          .where((e) => !e.isSystem)
          .length;
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        after > before
            ? 'Added ${after - before} glossary term(s) to this project'
            : 'No new terms: the project already has them all',
      ),
    ),
  );
}
