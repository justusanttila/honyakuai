import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The contents of a long menu: its search box, which stays in view, and
/// the entries scrolling under it.
///
/// The list opens with the selected entry around the middle, so the ones
/// near it show both ways, and goes back to it when the search is cleared or
/// the entries are narrowed another way. Typing a search starts the results
/// from the top.
class MenuSearchList extends StatefulWidget {
  const MenuSearchList({
    super.key,
    required this.search,
    required this.query,
    this.filter = '',
    required this.selected,
    required this.children,
  });

  /// The tallest a menu holding this list gets, its padding included.
  static const maxMenuHeight = 560.0;

  final Widget search;

  /// What is typed in [search].
  final String query;

  /// What else narrows the entries.
  final String filter;

  /// The index in [children] of the selected entry, or -1 to open at the
  /// top.
  final int selected;

  final List<Widget> children;

  @override
  State<MenuSearchList> createState() => _MenuSearchListState();
}

class _MenuSearchListState extends State<MenuSearchList> {
  /// The menu's own padding, and the room it leaves to the screen's edges.
  static const _menuPadding = 16.0;
  static const _screenMargin = 16.0;

  final _scroll = ScrollController();
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSelected());
  }

  @override
  void didUpdateWidget(MenuSearchList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query == oldWidget.query && widget.filter == oldWidget.filter) {
      return;
    }
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (widget.query.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showSelected());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showSelected() {
    if (!mounted) return;
    final entry = _selectedKey.currentContext?.findRenderObject();
    if (entry == null || !_scroll.hasClients) return;
    // Only this list: Scrollable.ensureVisible would scroll the settings
    // behind the menu too, which closes it.
    _scroll.position.ensureVisible(entry, alignment: 0.5);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context);
    final room =
        screen.size.height -
        screen.padding.vertical -
        screen.viewInsets.vertical -
        _screenMargin;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.max(
          0,
          math.min(MenuSearchList.maxMenuHeight, room) - _menuPadding,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          widget.search,
          Flexible(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, child) in widget.children.indexed)
                      i == widget.selected
                          ? KeyedSubtree(key: _selectedKey, child: child)
                          : child,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
