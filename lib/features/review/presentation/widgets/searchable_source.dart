import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/open_link.dart';

/// Original text in the Ask panel whose words can be selected, to copy or
/// to look up on the web.
class SearchableSource extends StatefulWidget {
  const SearchableSource({super.key, required this.child});

  final Widget child;

  @override
  State<SearchableSource> createState() => _SearchableSourceState();
}

class _SearchableSourceState extends State<SearchableSource> {
  String _selected = '';

  @override
  Widget build(BuildContext context) => SelectionArea(
    onSelectionChanged: (content) =>
        _selected = (content?.plainText ?? '').trim(),
    contextMenuBuilder: (_, state) => AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        for (final item in state.contextMenuButtonItems)
          if (item.type == ContextMenuButtonType.copy) item,
        if (_selected.isNotEmpty)
          ContextMenuButtonItem(
            label: 'Search the web',
            onPressed: () {
              final words = _selected;
              state.hideToolbar();
              searchTheWeb(context, words);
            },
          ),
        for (final item in state.contextMenuButtonItems)
          if (item.type == ContextMenuButtonType.selectAll) item,
      ],
    ),
    child: widget.child,
  );
}
