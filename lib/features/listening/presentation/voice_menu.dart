import 'package:material_ui/material_ui.dart';

import '../../settings/presentation/widgets/menu_search_field.dart';
import '../../settings/presentation/widgets/menu_search_list.dart';

/// The tags a [VoiceMenu] is narrowed to.
class VoiceFilter {
  /// The labels of those that are on.
  final on = <String>{};
  bool onlyFavorites = false;
}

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
    this.filter,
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

  /// The tags that are on, kept by the caller for the next time the list
  /// opens. Without it they are gone when the list closes.
  final VoiceFilter? filter;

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

  VoiceFilter _own = VoiceFilter();

  VoiceFilter get _filter => widget.filter ?? _own;

  /// The indexes of those that were favorites when the menu opened: they stay
  /// first, and the list still, while others are chosen.
  Set<int> _first = const {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String? _detail(T entry) => widget.detailOf?.call(entry);

  /// The tags that tell some entries from the others. One that was left on in
  /// another service's list does nothing where it isn't shown.
  Iterable<({String label, int group, bool Function(T entry) isOf})>
  get _shownTags => widget.tags.where(
    (tag) => widget.entries.any(tag.isOf) && !widget.entries.every(tag.isOf),
  );

  bool get _hasFavorites =>
      _first.isNotEmpty || widget.entries.any(_isFavorite);

  List<(int, T)> get _found {
    final query = _search.text.trim();
    final onlyFavorites = _filter.onlyFavorites && _hasFavorites;
    final tags = [
      for (final tag in _shownTags)
        if (_filter.on.contains(tag.label)) tag,
    ];
    final found = [
      for (final (i, entry) in widget.entries.indexed)
        if (menuEntryMatches(
              '${widget.titleOf(entry)} ${_detail(entry) ?? ''}',
              query,
            ) &&
            tags.every((tag) => tag.isOf(entry)) &&
            (!onlyFavorites || _isFavorite(entry) || _first.contains(i)))
          (i, entry),
    ];
    return [
      ...found.where((e) => _first.contains(e.$1)),
      ...found.where((e) => !_first.contains(e.$1)),
    ];
  }

  bool _isFavorite(T entry) => widget.favorites?.has(entry) ?? false;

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
    final shown = _shownTags.toList();
    if (shown.isEmpty && !_hasFavorites) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (_hasFavorites)
            chip(
              'Favorites',
              _filter.onlyFavorites,
              (on) => _filter.onlyFavorites = on,
            ),
          for (final tag in shown)
            chip(tag.label, _filter.on.contains(tag.label), (on) {
              _filter.on.removeWhere(
                (label) => widget.tags.any(
                  (other) => other.label == label && other.group == tag.group,
                ),
              );
              if (!on) return;
              // One that no voice has together with this would leave nothing.
              _filter.on.removeWhere(
                (label) => widget.tags.any(
                  (other) =>
                      other.label == label &&
                      !widget.entries.any((e) => other.isOf(e) && tag.isOf(e)),
                ),
              );
              _filter.on.add(tag.label);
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
          _own = VoiceFilter();
        });
      },
      menuChildren: [
        MenuSearchList(
          query: _search.text.trim(),
          filter: '${_filter.on} ${_filter.onlyFavorites}',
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
