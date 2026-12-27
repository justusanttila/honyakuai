import 'package:material_ui/material_ui.dart';

import '../../settings/presentation/widgets/menu_search_field.dart';
import '../../settings/presentation/widgets/menu_search_list.dart';

/// A field that opens a long list with a search box on top, for the models
/// and voices of a service: some have hundreds.
class VoiceMenu<T> extends StatefulWidget {
  const VoiceMenu({
    super.key,
    required this.label,
    required this.hint,
    required this.entries,
    required this.selected,
    required this.shown,
    required this.titleOf,
    this.detailOf,
    required this.onChosen,
  });

  final String label;

  /// What the search box says.
  final String hint;
  final List<T> entries;

  /// The index in [entries] of the one in use, or -1.
  final int selected;

  /// The name of the one in use, which the list may not have any more.
  final String shown;
  final String Function(T entry) titleOf;

  /// A second line, or null for none.
  final String? Function(T entry)? detailOf;
  final ValueChanged<T> onChosen;

  @override
  State<VoiceMenu<T>> createState() => _VoiceMenuState<T>();
}

class _VoiceMenuState<T> extends State<VoiceMenu<T>> {
  final _menu = MenuController();
  final _search = TextEditingController();

  /// The field's width, for the menu's, as measured when it opened.
  double _width = 280;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String? _detail(T entry) => widget.detailOf?.call(entry);

  List<(int, T)> get _found {
    final query = _search.text.trim();
    return [
      for (final (i, entry) in widget.entries.indexed)
        if (menuEntryMatches(
          '${widget.titleOf(entry)} ${_detail(entry) ?? ''}',
          query,
        ))
          (i, entry),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = _found;
    return MenuAnchor(
      controller: _menu,
      crossAxisUnconstrained: false,
      style: MenuStyle(
        minimumSize: WidgetStatePropertyAll(Size(_width, 0)),
        maximumSize: WidgetStatePropertyAll(
          Size(_width, MenuSearchList.maxMenuHeight),
        ),
      ),
      alignmentOffset: const Offset(0, 4),
      onClose: () {
        if (mounted && _search.text.isNotEmpty) setState(_search.clear);
      },
      menuChildren: [
        MenuSearchList(
          query: _search.text.trim(),
          selected: found.indexWhere((e) => e.$1 == widget.selected),
          search: MenuSearchField(
            controller: _search,
            hint: widget.hint,
            onChanged: (_) => setState(() {}),
            onSubmitted: () {
              if (_search.text.trim().isEmpty || _found.isEmpty) return;
              final first = _found.first.$2;
              _menu.close();
              widget.onChosen(first);
            },
          ),
          children: [
            for (final (i, entry) in found)
              MenuItemButton(
                onPressed: () => widget.onChosen(entry),
                style: menuEntryStyle(context, selected: i == widget.selected),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.titleOf(entry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_detail(entry) case final detail?)
                        Text(
                          detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (found.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Nothing matches'),
              ),
          ],
        ),
      ],
      builder: (context, controller, _) => InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          if (controller.isOpen) return controller.close();
          final width = (context.findRenderObject() as RenderBox?)?.size.width;
          if (width != null && width != _width) {
            setState(() => _width = width);
          }
          controller.open();
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: widget.label,
            border: const OutlineInputBorder(),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(
            widget.shown,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
