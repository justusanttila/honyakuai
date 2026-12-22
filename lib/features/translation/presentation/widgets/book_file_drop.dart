import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../../core/navigation/top_page.dart';
import '../../../../core/presentation/app_snack_bar.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../../translation_file/domain/translation_file.dart';
import 'syosetu_import_dialog.dart';

/// Whether this platform lets files be dragged onto the window.
bool get fileDropsWork =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Lets a book file be dragged onto the window from anywhere in the app:
/// the window shows where it goes while it is held over it, and a drop
/// opens the Import screen with the file chosen, so its series and
/// options can still be set before it is added.
class BookFileDropHost extends StatefulWidget {
  const BookFileDropHost({super.key, required this.child});

  final Widget child;

  @override
  State<BookFileDropHost> createState() => _BookFileDropHostState();
}

class _BookFileDropHostState extends State<BookFileDropHost> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    if (!fileDropsWork) return widget.child;
    return DropTarget(
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (details) {
        setState(() => _over = false);
        final paths = [for (final file in details.files) file.path];
        bookFileDropped(paths);
      },
      child: Stack(
        children: [
          widget.child,
          if (_over) const Positioned.fill(child: DropHint()),
        ],
      ),
    );
  }
}

/// Opens the Import screen for the first of [paths] that the app can read
/// as a book, or says why nothing happens.
void bookFileDropped(List<String> paths) {
  final context = appNavigatorKey.currentContext;
  if (context == null || paths.isEmpty) return;
  for (final path in paths) {
    if (InputStyleRegistry.findForFile(path) != null ||
        TranslationFile.isPath(path)) {
      showImportDialog(context, droppedFile: path);
      return;
    }
  }
  Snacks.of(context).warning(
    '${p.basename(paths.first)} is not a book file HonyakuAI reads. '
    'Drop an EPUB, a translation file (.honyaku) or a saved Syosetu page '
    '(.html).',
  );
}

/// What covers the window while a file is held over it.
class DropHint extends StatelessWidget {
  const DropHint({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: ColoredBox(
        key: const Key('book-drop-hint'),
        color: scheme.surface.withValues(alpha: 0.85),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.primary, width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.file_download_outlined,
                  size: 48,
                  color: scheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'Drop a book file to import it',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'EPUB, translation file or a saved Syosetu page',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
