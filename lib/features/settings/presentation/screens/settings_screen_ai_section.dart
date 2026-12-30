part of 'settings_screen.dart';

Widget buildApiKeyField(
  WidgetRef ref,
  TextEditingController apiKeyController,
  bool isLocalProvider, {
  bool keyOptional = false,
}) {
  return TextField(
    controller: apiKeyController,
    decoration: InputDecoration(
      labelText: 'API Key',
      border: const OutlineInputBorder(),
      prefixIcon: const Icon(Icons.key),
      hintText: isLocalProvider
          ? 'Not required for local providers'
          : keyOptional
              ? 'Optional for a custom provider'
              : null,
    ),
    obscureText: true,
    enabled: !isLocalProvider,
    onChanged: (value) {
      ref.read(apiKeyProvider.notifier).state = value;
    },
  );
}

/// The provider, its API key and its model, in the order they are set up:
/// each provider keeps its own key, and the models load with that key.
Widget buildProviderModelSection(
  BuildContext context,
  WidgetRef ref,
  String selectedModel,
  AsyncValue<List<String>> availableModels, {
  required Widget apiKeyField,
}) {
  return _SectionCard(
    title: 'Provider & Model',
    children: [
      const _ProviderSelector(),
      const SizedBox(height: 16),
      apiKeyField,
      const SizedBox(height: 16),
      buildModelSelector(context, ref, selectedModel, availableModels),
      const SizedBox(height: 16),
      const ReportAiContentButton(),
    ],
  );
}

/// The provider list: the popular providers, those given a key and the
/// user's custom ones, then Show more for the rest, Fake AI and Add custom
/// provider. A custom provider shows its address under the list, with
/// Rename and Remove. A search box at the top looks through every
/// provider, the hidden ones included.
class _ProviderSelector extends ConsumerStatefulWidget {
  const _ProviderSelector();

  @override
  ConsumerState<_ProviderSelector> createState() => _ProviderSelectorState();
}

class _ProviderSelectorState extends ConsumerState<_ProviderSelector> {
  /// Whether the open menu shows the less used providers too.
  bool _showAll = false;

  /// The field's width, for the menu's, as measured when it opened.
  double _menuWidth = 280;

  final _address = TextEditingController();
  String? _addressFor;

  final _menu = MenuController();
  final _search = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(aiProviderProvider);
    final customs = ref.watch(customProvidersProvider);
    final configured =
        ref.watch(backendsWithKeysProvider).value ?? const <mpa.ApiBackend>{};
    final menu = mpa.ProviderMenu.build(
      configured: configured,
      customs: customs,
      selected: selected,
    );
    final custom = menu.find(selected)?.custom;
    if (_addressFor != selected) {
      _addressFor = selected;
      _address.text = custom?.baseUrl ?? '';
    }

    final primary = Theme.of(context).colorScheme.primary;

    Widget action(
      IconData icon,
      String label,
      VoidCallback onPressed, {
      bool close = true,
    }) =>
        MenuItemButton(
          closeOnActivate: close,
          leadingIcon: Icon(icon, size: 18, color: primary),
          onPressed: onPressed,
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: primary),
          ),
        );

    Widget entry(String id, String label) => MenuItemButton(
          onPressed: () => ref.read(aiProviderProvider.notifier).state = id,
          style: menuEntryStyle(context, selected: id == selected),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: id == selected
                ? TextStyle(color: primary, fontWeight: FontWeight.w600)
                : null,
          ),
        );

    // While searching, every provider is a candidate, Fake AI too.
    List<(String, String)> search(String query) => [
          for (final choice in [...menu.main, ...menu.more])
            if (menuEntryMatches(choice.label, query))
              (choice.id, choice.label),
          if (menuEntryMatches(AIProvider.fakeai.label, query))
            (AIProvider.fakeaiId, AIProvider.fakeai.label),
        ];
    final query = _search.text.trim();
    final found = search(query);

    final shown = selected == AIProvider.fakeaiId
        ? AIProvider.fakeai.label
        : menu.find(selected)?.label ?? selected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuAnchor(
          controller: _menu,
          // Lets the menu take the field's width rather than its widest
          // entry's.
          crossAxisUnconstrained: false,
          style: MenuStyle(
            minimumSize: WidgetStatePropertyAll(Size(_menuWidth, 0)),
            maximumSize: WidgetStatePropertyAll(Size(_menuWidth, 560)),
          ),
          alignmentOffset: const Offset(0, 4),
          // Each opening starts with the short list again.
          onClose: () {
            if (!mounted) return;
            if (_showAll || _search.text.isNotEmpty) {
              setState(() {
                _showAll = false;
                _search.clear();
              });
            }
          },
          menuChildren: [
            MenuSearchField(
              controller: _search,
              hint: 'Search providers',
              onChanged: (_) => setState(() {}),
              onSubmitted: () {
                final query = _search.text.trim();
                final found = search(query);
                if (query.isEmpty || found.isEmpty) return;
                _menu.close();
                ref.read(aiProviderProvider.notifier).state = found.first.$1;
              },
            ),
            if (query.isNotEmpty) ...[
              for (final (id, label) in found) entry(id, label),
              if (found.isEmpty) const _NothingFound('No provider matches'),
            ] else ...[
              for (final choice in menu.main) entry(choice.id, choice.label),
              if (_showAll)
                for (final choice in menu.more) entry(choice.id, choice.label)
              else if (menu.more.isNotEmpty)
                // Stays open and grows, rather than closing.
                action(
                  Icons.expand_more,
                  'Show more providers',
                  () => setState(() => _showAll = true),
                  close: false,
                ),
              entry(AIProvider.fakeaiId, AIProvider.fakeai.label),
            ],
            action(Icons.add, 'Add custom provider…', _add),
          ],
          builder: (context, controller, _) => InkWell(
            key: const Key('provider-field'),
            borderRadius: BorderRadius.circular(4),
            onTap: () {
              if (controller.isOpen) return controller.close();
              // The menu is as wide as the field.
              final width = (context.findRenderObject() as RenderBox?)?.size.width;
              if (width != null && width != _menuWidth) {
                setState(() => _menuWidth = width);
              }
              controller.open();
            },
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'AI Provider',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.cloud),
                suffixIcon: Icon(Icons.arrow_drop_down),
              ),
              child: Text(shown, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
        if (custom != null) ...[
          const SizedBox(height: 16),
          TextField(
            key: const Key('custom-provider-address'),
            controller: _address,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Address',
              hintText: 'e.g. http://localhost:5001/v1',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.link),
            ),
            onChanged: (value) => _update(
              custom.id,
              (p) => p.copyWith(
                baseUrl: value.trim(),
                clearBaseUrl: value.trim().isEmpty,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Rename'),
                onPressed: () => _rename(custom),
              ),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Remove'),
                onPressed: () => _remove(custom),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _update(
    String id,
    mpa.CustomProvider Function(mpa.CustomProvider p) change,
  ) {
    final customs = ref.read(customProvidersProvider.notifier);
    customs.state = [
      for (final p in customs.state) p.id == id ? change(p) : p,
    ];
  }

  Future<void> _add() async {
    final name = await _askName(context, 'Add custom provider', '');
    if (name == null || !mounted) return;
    final added = mpa.CustomProvider(id: mpa.CustomProvider.newId(), name: name);
    final customs = ref.read(customProvidersProvider.notifier);
    customs.state = [...customs.state, added];
    ref.read(aiProviderProvider.notifier).state = added.id;
  }

  Future<void> _rename(mpa.CustomProvider custom) async {
    final name = await _askName(
      context,
      'Rename provider',
      mpa.CustomProvider.displayName(custom),
    );
    if (name != null && mounted) {
      _update(custom.id, (p) => p.copyWith(name: name));
    }
  }

  /// Removes the custom provider, after asking, and moves to the first
  /// provider with a key, or Anthropic.
  Future<void> _remove(mpa.CustomProvider custom) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove provider?'),
        content: Text(
          '${mpa.CustomProvider.displayName(custom)} and its address and API '
          'key are removed from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final configured = ref.read(backendsWithKeysProvider).value ?? const {};
    final next = mpa.ApiBackend.values.where(configured.contains).firstOrNull ??
        mpa.ApiBackend.anthropic;
    ref.read(aiProviderProvider.notifier).state = next.name;
    final customs = ref.read(customProvidersProvider.notifier);
    customs.state = [
      for (final p in customs.state)
        if (p.id != custom.id) p,
    ];
    await ref.read(settingsServiceProvider).removeCustomProvider(custom.id);
  }
}

/// Said in a searched menu when nothing matches.
class _NothingFound extends StatelessWidget {
  const _NothingFound(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          text,
          style: TextStyle(color: Theme.of(context).hintColor),
        ),
      );
}

/// Asks for a provider's name; null when cancelled or left blank.
Future<String?> _askName(BuildContext context, String title, String initial) async {
  final name = await showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(title: title, initial: initial),
  );
  return name == null || name.trim().isEmpty ? null : name.trim();
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_name.text);

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'e.g. KoboldCpp at home',
          ),
          onSubmitted: (_) => _submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Save')),
        ],
      );
}

Widget buildModelSelector(
  BuildContext context,
  WidgetRef ref,
  String selectedModel,
  AsyncValue<List<String>> availableModels,
) {
  final modelsNotifier = ref.read(availableModelsProvider.notifier);

  Widget reloadButton({String tooltip = 'Reload models'}) {
    return IconButton(
      icon: const Icon(Icons.refresh),
      tooltip: tooltip,
      onPressed: () => modelsNotifier.fetchModels(),
    );
  }

  Widget selectorRow(Widget selector, {String tooltip = 'Reload models'}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: selector),
        const SizedBox(width: 8),
        SizedBox(
          height: 56,
          child: Center(child: reloadButton(tooltip: tooltip)),
        ),
      ],
    );
  }

  return availableModels.when(
    data: (models) {
      if (models.isEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            selectorRow(
              const TextField(
                decoration: InputDecoration(
                  labelText: 'Model',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.psychology),
                ),
                enabled: false,
              ),
              tooltip: 'Load models',
            ),
            const SizedBox(height: 4),
            Text(
              'Tap reload to fetch available models',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      }

      if (!models.contains(selectedModel)) {
        Future(
          () => ref.read(selectedModelProvider.notifier).state = models.first,
        );
      }

      return selectorRow(
        _ModelMenu(
          models: models,
          selected: models.contains(selectedModel) ? selectedModel : models.first,
        ),
      );
    },
    loading: () => const LinearProgressIndicator(),
    error: (error, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        selectorRow(
          const TextField(
            decoration: InputDecoration(
              labelText: 'Model',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.psychology),
            ),
            enabled: false,
          ),
          tooltip: 'Retry loading models',
        ),
        const SizedBox(height: 4),
        Text(
          'Failed to load: ${error.toString()}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.red,
              ),
        ),
      ],
    ),
  );
}

/// The model field and its menu. Some providers offer hundreds of models,
/// so the open list has a search box on top.
class _ModelMenu extends ConsumerStatefulWidget {
  const _ModelMenu({required this.models, required this.selected});

  final List<String> models;
  final String selected;

  @override
  ConsumerState<_ModelMenu> createState() => _ModelMenuState();
}

class _ModelMenuState extends ConsumerState<_ModelMenu> {
  final _menu = MenuController();
  final _search = TextEditingController();

  /// The field's width, for the menu's, as measured when it opened.
  double _menuWidth = 280;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> _found(String query) => [
        for (final model in widget.models)
          if (menuEntryMatches(model, query)) model,
      ];

  void _choose(String model) =>
      ref.read(selectedModelProvider.notifier).state = model;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final found = _found(_search.text.trim());
    final backend = ref.watch(currentAiProviderProvider).backend;
    final price = mpa.ModelPrices.of(backend, widget.selected);

    return MenuAnchor(
      controller: _menu,
      // Lets the menu take the field's width rather than its widest entry's.
      crossAxisUnconstrained: false,
      style: MenuStyle(
        minimumSize: WidgetStatePropertyAll(Size(_menuWidth, 0)),
        maximumSize: WidgetStatePropertyAll(Size(_menuWidth, MenuSearchList.maxMenuHeight)),
      ),
      alignmentOffset: const Offset(0, 4),
      // Each opening starts with the whole list again.
      onClose: () {
        if (mounted && _search.text.isNotEmpty) setState(_search.clear);
      },
      menuChildren: [
        MenuSearchList(
          query: _search.text.trim(),
          selected: found.indexOf(widget.selected),
          search: MenuSearchField(
            controller: _search,
            hint: 'Search models',
            onChanged: (_) => setState(() {}),
            onSubmitted: () {
              final query = _search.text.trim();
              final found = _found(query);
              if (query.isEmpty || found.isEmpty) return;
              _menu.close();
              _choose(found.first);
            },
          ),
          children: [
            for (final model in found)
              MenuItemButton(
                onPressed: () => _choose(model),
                style: menuEntryStyle(
                  context,
                  selected: model == widget.selected,
                ),
                child: _PricedModel(
                  model: model,
                  price: mpa.ModelPrices.of(backend, model),
                  style: model == widget.selected
                      ? TextStyle(color: primary, fontWeight: FontWeight.w600)
                      : null,
                ),
              ),
            if (found.isEmpty) const _NothingFound('No model matches'),
          ],
        ),
      ],
      builder: (context, controller, _) => InkWell(
        key: const Key('model-field'),
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          if (controller.isOpen) return controller.close();
          // The menu is as wide as the field.
          final width = (context.findRenderObject() as RenderBox?)?.size.width;
          if (width != null && width != _menuWidth) {
            setState(() => _menuWidth = width);
          }
          controller.open();
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Model',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.psychology),
            suffixIcon: const Icon(Icons.arrow_drop_down),
            helperText: price == null
                ? null
                : '${_priceText(price)}${price.isFree ? '' : ' per million tokens'}',
          ),
          child: Text(
            widget.selected,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        ),
      ),
    );
  }
}

/// "$0.12 in · $0.36 out", in dollars per million tokens.
String _priceText(mpa.ModelPrice price) => price.isFree
    ? 'Free'
    : '${price.inputText} in · ${price.outputText} out';

/// A model in the list, with its price under it when the provider gives
/// one.
class _PricedModel extends StatelessWidget {
  const _PricedModel({required this.model, required this.price, this.style});

  final String model;
  final mpa.ModelPrice? price;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      model,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: style,
    );
    final price = this.price;
    if (price == null) return name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        name,
        Text(
          _priceText(price),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
