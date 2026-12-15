import 'package:material_ui/material_ui.dart';

/// Opens a popup menu of [items] where the mouse was right-clicked
/// ([globalPosition]) and returns the chosen value, as desktop apps do.
Future<T?> showMenuAt<T>(
  BuildContext context,
  Offset globalPosition,
  List<PopupMenuEntry<T>> items,
) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final at = overlay.globalToLocal(globalPosition);
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(
      at.dx,
      at.dy,
      overlay.size.width - at.dx,
      overlay.size.height - at.dy,
    ),
    items: items,
  );
}
