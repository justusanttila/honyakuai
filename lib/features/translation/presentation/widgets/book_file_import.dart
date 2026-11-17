import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/settings_provider.dart';
import '../../../../core/utils/platform_files.dart';
import '../../../../services/app_logger.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';

/// Picks a book file of the chosen input format and adds it to series
/// [projectId], or to a series of its own when that is null, then opens its
/// page. [onPicked] runs once a file is chosen, before it is added (an
/// import dialog closes itself there). A file that is already a book of
/// another series opens there instead, so its translation is never split
/// over two glossaries.
Future<void> pickAndAddBookFile(
  BuildContext context,
  WidgetRef ref, {
  int? projectId,
  VoidCallback? onPicked,
}) async {
  // Read before any await: the caller may be gone once the file is added.
  final controller = ref.read(projectControllerProvider);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final parser = InputStyleRegistry.findById(ref.read(inputStyleIdProvider));
  final extensions =
      parser?.supportedExtensions.map((e) => e.replaceAll('.', '')).toList() ??
      ['epub'];

  final String? path;
  try {
    path = await pickFileWithExtensions(extensions, keepIn: 'books');
  } on WrongFileTypeException catch (e) {
    // Phones can't filter the picker by extension.
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return;
  }
  if (path == null) return;
  onPicked?.call();

  try {
    final book = await controller.addFile(path, projectId: projectId);
    await BookRoutes.openPageWith(navigator, container, book.id);
  } on BookInOtherProjectException catch (e) {
    await BookRoutes.openPageWith(navigator, container, e.book.id);
    messenger.showSnackBar(SnackBar(content: Text('$e It is open there now.')));
  } catch (e) {
    AppLogger().e('Error adding book $path: $e');
    messenger.showSnackBar(
      SnackBar(content: Text('Could not add the book: $e')),
    );
  }
}
