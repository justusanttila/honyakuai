import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/settings_provider.dart';
import '../../../../core/utils/platform_files.dart';
import '../../../../services/app_logger.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../projects/domain/project_library.dart';
import '../../../translation_file/domain/translation_file.dart';
import '../../../translation_file/presentation/translation_file_dialog.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// Picks a book file of the chosen input format and adds it to series
/// [projectId], or to a series of its own when that is null, then opens its
/// page. A translation file (.honyaku) brings its own book or adds to the
/// one it is of. [onPicked] runs once a file is chosen, before it is added (an
/// import dialog closes itself there). A file that is already a book of
/// another series opens there instead, so its translation is never split
/// over two glossaries.
Future<void> pickAndAddBookFile(
  BuildContext context,
  WidgetRef ref, {
  int? projectId,
  VoidCallback? onPicked,
  bool readAsIs = false,
}) async {
  // Read before any await: the caller may be gone once the file is added.
  final controller = ref.read(projectControllerProvider);
  final snacks = Snacks.of(context);
  final navigator = Navigator.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final parser = InputStyleRegistry.findById(ref.read(inputStyleIdProvider));
  final extensions =
      parser?.supportedExtensions.map((e) => e.replaceAll('.', '')).toList() ??
      ['epub'];
  // A translation file is offered whatever the format chosen.
  extensions.add(TranslationFile.extension);

  final String? path;
  try {
    path = await pickFileWithExtensions(extensions, keepIn: 'books');
  } on WrongFileTypeException catch (e) {
    // Phones can't filter the picker by extension.
    snacks.warning('$e');
    return;
  }
  if (path == null) return;
  onPicked?.call();
  await _add(
    controller,
    snacks,
    navigator,
    container,
    path,
    projectId,
    readAsIs,
  );
}

/// Adds the book file at [path] (dropped on the window rather than picked)
/// like [pickAndAddBookFile] does once a file is chosen.
Future<void> addBookFile(
  BuildContext context,
  WidgetRef ref,
  String path, {
  int? projectId,
  bool readAsIs = false,
}) => _add(
  ref.read(projectControllerProvider),
  Snacks.of(context),
  Navigator.of(context),
  ProviderScope.containerOf(context, listen: false),
  path,
  projectId,
  readAsIs,
);

Future<void> _add(
  ProjectController controller,
  Snacks snacks,
  NavigatorState navigator,
  ProviderContainer container,
  String path,
  int? projectId,
  bool readAsIs,
) async {
  if (TranslationFile.isPath(path)) {
    await importTranslationFile(
      navigator,
      container,
      snacks,
      path,
      projectId: projectId,
    );
    return;
  }
  try {
    final book = await controller.addFile(
      path,
      projectId: projectId,
      readAsIs: readAsIs,
    );
    await BookRoutes.openPageWith(navigator, container, book.id);
  } on BookInOtherProjectException catch (e) {
    await BookRoutes.openPageWith(navigator, container, e.book.id);
    snacks.info('$e It is open there now.');
  } catch (e) {
    AppLogger().e('Error adding book $path: $e');
    snacks.error('Could not add the book: $e');
  }
}
