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
    this.tags = const [],
    this.favorites,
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

  /// What the list can be narrowed to with a tap. Only one of a group is on
  /// at a time.
  final List<({String label, int group, bool Function(T entry) isOf})> tags;

  /// Which entries come first, and what turns that on and off; null for a
  /// list without favorites.
  final ({
    bool Function(T entry) has,
    void Function(T entry, bool favorite) onChanged,
  })?
  favorites;
  final ValueChanged<T> onChosen;

  @override
  State<VoiceMenu<T>> createState() => _VoiceMenuState<T>();
}

class _VoiceMenuState<T> extends State<VoiceMenu<T>> {
  final _menu = MenuController();
  final _search = TextEditingController();

  /// The field's width, for the menu's, as measured when it opened.
  double _width = 280;

  /// The labels of the tags that are on, and whether only the favorites show.
  final _on = <String>{};
  bool _onlyFavorites = false;

  /// The indexes of those that were favorites when the menu opened: they stay
  /// first, and the list still, while others are chosen.
  Set<int> _first = const {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String? _detail(T entry) => widget.detailOf?.call(entry);

  List<(int, T)> get _found {
    final query = _search.text.trim();
    final tags = widget.tags.where((tag) => _on.contains(tag.label));
    final found = [
      for (final (i, entry) in widget.entries.indexed)
        if (menuEntryMatches(
              '${widget.titleOf(entry)} ${_detail(entry) ?? ''}',
              query,
            ) &&
            tags.every((tag) => tag.isOf(entry)) &&
            (!_onlyFavorites || _isFavorite(entry) || _first.contains(i)))
          (i, entry),
    ];
    return [
      ...found.where((e) => _first.contains(e.$1)),
      ...found.where((e) => !_first.contains(e.$1)),
    ];
  }

  bool _isFavorite(T entry) => widget.favorites?.has(entry) ?? false;

  /// The tags that tell some entries from the others.
  Widget _tags() {
    Widget chip(String label, bool on, ValueChanged<bool> onSelected) =>
        FilterChip(
          label: Text(label),
          selected: on,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onSelected: (on) => setState(() => onSelected(on)),
        );
    final shown = [
      for (final tag in widget.tags)
        if (widget.entries.any(tag.isOf) && !widget.entries.every(tag.isOf))
          tag,
    ];
    final favorites = widget.entries.any(_isFavorite) || _onlyFavorites;
    if (shown.isEmpty && !favorites) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (favorites)
            chip('Favorites', _onlyFavorites, (on) => _onlyFavorites = on),
          for (final tag in shown)
            chip(tag.label, _on.contains(tag.label), (on) {
              _on.removeWhere(
                (label) => widget.tags.any(
                  (other) => other.label == label && other.group == tag.group,
                ),
              );
              if (on) _on.add(tag.label);
            }),
        ],
      ),
    );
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
        if (!mounted) return;
        setState(() {
          _search.clear();
          _on.clear();
          _onlyFavorites = false;
        });
      },
      menuChildren: [
        MenuSearchList(
          query: '${_search.text.trim()} $_on $_onlyFavorites',
          selected: found.indexWhere((e) => e.$1 == widget.selected),
          search: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: MenuSearchField(
                      controller: _search,
                      hint: widget.hint,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: () {
                        if (_search.text.trim().isEmpty || _found.isEmpty) {
                          return;
                        }
                        final first = _found.first.$2;
                        _menu.close();
                        widget.onChosen(first);
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close the list',
                    icon: const Icon(Icons.close),
                    onPressed: _menu.close,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
              _tags(),
            ],
          ),
          children: [
            for (final (i, entry) in found)
              MenuItemButton(
                onPressed: () => widget.onChosen(entry),
                style: menuEntryStyle(context, selected: i == widget.selected),
                trailingIcon: widget.favorites == null
                    ? null
                    : IconButton(
                        tooltip: _isFavorite(entry)
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        icon: Icon(
                          _isFavorite(entry) ? Icons.star : Icons.star_border,
                          color: _isFavorite(entry)
                              ? const Color(0xFFF5A623)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed: () => widget.favorites!.onChanged(
                          entry,
                          !_isFavorite(entry),
                        ),
                      ),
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
          setState(() {
            _width = width ?? _width;
            _first = {
              for (final (i, entry) in widget.entries.indexed)
                if (_isFavorite(entry)) i,
            };
          });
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
