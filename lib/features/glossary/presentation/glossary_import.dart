import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import 'providers/glossary_provider.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// Lets the user pick a glossary YAML file and adds its terms to the open
/// project's glossary, saying in a snack bar how many were new.
Future<void> pickAndImportGlossary(BuildContext context, WidgetRef ref) async {
  final snacks = Snacks.of(context);
  final String? yamlPath;
  try {
    yamlPath = await pickFileWithExtensions(const [
      'yaml',
      'yml',
    ], keepIn: 'glossaries');
  } on WrongFileTypeException catch (e) {
    // Phones can't filter the picker by extension.
    snacks.warning('$e');
    return;
  }
  if (yamlPath == null) return;

  try {
    final added = await ref
        .read(glossaryManagerProvider.notifier)
        .importFromYaml(yamlPath);
    snacks.success(
      added > 0
          ? 'Added $added glossary term(s) to this series'
          : 'No new terms: the series already has them all',
    );
  } catch (e) {
    AppLogger().w('Failed to import glossary from $yamlPath', error: e);
    snacks.error(
      'Failed to import glossary: ${e is FormatException ? e.message : e}',
    );
  }
}
