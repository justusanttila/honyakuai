part of 'settings_screen.dart';

Widget buildApiKeySection(
  WidgetRef ref,
  TextEditingController apiKeyController,
  bool isLocalProvider,
) {
  return _SectionCard(
    title: 'API Key',
    children: [
      TextField(
        controller: apiKeyController,
        decoration: InputDecoration(
          labelText: 'API Key',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.key),
          hintText: isLocalProvider ? 'Not required for local providers' : null,
        ),
        obscureText: true,
        enabled: !isLocalProvider,
        onChanged: (value) {
          ref.read(apiKeyProvider.notifier).state = value;
        },
      ),
    ],
  );
}

Widget buildProviderModelSection(
  BuildContext context,
  WidgetRef ref,
  AIProviderType aiProvider,
  String selectedModel,
  AsyncValue<List<String>> availableModels,
) {
  return _SectionCard(
    title: 'Provider & Model',
    children: [
      DropdownButtonFormField<AIProviderType>(
        isExpanded: true,
        initialValue: aiProvider,
        decoration: const InputDecoration(
          labelText: 'AI Provider',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.cloud),
        ),
        items: AIProviderType.values
            .map(
              (p) => DropdownMenuItem(
                value: p,
                child: Text(p.name.toUpperCase()),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) {
            ref.read(aiProviderProvider.notifier).state = value;
          }
        },
      ),
      const SizedBox(height: 16),
      buildModelSelector(context, ref, selectedModel, availableModels),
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
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue:
              models.contains(selectedModel) ? selectedModel : models.first,
          decoration: const InputDecoration(
            labelText: 'Model',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.psychology),
          ),
          items: models
              .map(
                (model) => DropdownMenuItem(
                  value: model,
                  child: Text(model, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              ref.read(selectedModelProvider.notifier).state = value;
            }
          },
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
