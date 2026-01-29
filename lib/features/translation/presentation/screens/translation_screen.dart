import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../widgets/file_input_section.dart';
import '../widgets/chapter_selection_widget.dart';
import '../widgets/cost_estimate_widget.dart';
import '../widgets/progress_indicator_widget.dart';
import '../widgets/action_buttons_widget.dart';
import '../../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../data/models/translation_batch.dart';

class TranslationScreen extends HookConsumerWidget {
  const TranslationScreen({super.key});
  
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedChapters = useState<Set<int>>({});
    final batches = useState<List<TranslationBatch>>([]);
    final selectedBatchesList = useMemoized(() => batches.value.where((b) => selectedChapters.value.contains(b.id)).toList(), [batches.value, selectedChapters.value]);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Novel Translator'),
        actions: [
          IconButton(
            icon: const Icon(Icons.book),
            tooltip: 'Manage Glossary',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => const GlossaryEditorDialog(),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () {
              _showSettingsDialog(context, ref);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // API Key Configuration Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Configuration',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildApiKeyField(ref),
                    const SizedBox(height: 16),
                    _buildProviderSelector(ref),
                    const SizedBox(height: 16),
                    _buildModelSelector(ref),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // File Input Section
            const FileInputSection(),
            const SizedBox(height: 16),
            
            // Batch Selection
            Consumer(
              builder: (context, ref, child) {
                final epubPath = ref.watch(epubPathProvider);
                return epubPath != null
                  ? BatchSelectionWidget(
                      epubPath: epubPath,
                      selectedBatches: selectedChapters,
                      onBatchesLoaded: (loadedBatches) => batches.value = loadedBatches,
                    )
                  : const SizedBox.shrink();
              },
            ),
            const SizedBox(height: 16),
            
            // Cost Estimate
            if (selectedChapters.value.isNotEmpty)
              CostEstimateWidget(
                selectedBatches: selectedBatchesList,
              ),
            const SizedBox(height: 16),
            
            // Progress Indicator
            const ProgressIndicatorWidget(),
            const SizedBox(height: 16),
            
            // Action Buttons
            ActionButtonsWidget(
              selectedChapters: selectedChapters,
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildApiKeyField(WidgetRef ref) {
    final apiKey = ref.watch(apiKeyProvider);
    final aiProvider = ref.watch(aiProviderProvider);
    final isLocalProvider = aiProvider == AIProviderType.kobolcpp || aiProvider == AIProviderType.fakeai;
    
    return TextField(
      decoration: InputDecoration(
        labelText: 'API Key',
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.key),
        hintText: isLocalProvider ? 'Not required for local providers' : null,
      ),
      obscureText: true,
      enabled: !isLocalProvider,
      controller: TextEditingController(text: apiKey ?? ''),
      onChanged: (value) {
        ref.read(apiKeyProvider.notifier).state = value;
      },
    );
  }
  
  Widget _buildProviderSelector(WidgetRef ref) {
    final selectedProvider = ref.watch(aiProviderProvider);
    
    return DropdownButtonFormField<AIProviderType>(
      initialValue: selectedProvider,
      decoration: const InputDecoration(
        labelText: 'AI Provider',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.cloud),
      ),
      items: AIProviderType.values.map((provider) {
        return DropdownMenuItem(
          value: provider,
          child: Text(provider.name.toUpperCase()),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          ref.read(aiProviderProvider.notifier).state = value;
        }
      },
    );
  }
  
  Widget _buildModelSelector(WidgetRef ref) {
    final selectedModel = ref.watch(selectedModelProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final modelsNotifier = ref.read(availableModelsProvider.notifier);
    
    return availableModels.when(
      data: (models) {
        if (models.isEmpty) {
          return Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Model',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.psychology),
                    helperText: 'Click load button to fetch models',
                  ),
                  enabled: false,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => modelsNotifier.fetchModels(),
                tooltip: 'Load models',
              ),
            ],
          );
        }
        
        // Update selectedModel if it's not in the available models
        if (!models.contains(selectedModel)) {
          Future(() => ref.read(selectedModelProvider.notifier).state = models.first);
        }
        
        return Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: models.contains(selectedModel) ? selectedModel : models.first,
                decoration: const InputDecoration(
                  labelText: 'Model',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.psychology),
                ),
                items: models.map((model) {
                  return DropdownMenuItem(
                    value: model,
                    child: Text(model),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    ref.read(selectedModelProvider.notifier).state = value;
                  }
                },
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => modelsNotifier.fetchModels(),
              tooltip: 'Reload models',
            ),
          ],
        );
      },
      loading: () => const Row(
        children: [
          Expanded(child: LinearProgressIndicator()),
          SizedBox(width: 48), // Space for button
        ],
      ),
      error: (error, stack) => Row(
        children: [
          Expanded(
            child: TextField(
              decoration: InputDecoration(
                labelText: 'Model',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.psychology),
                errorText: 'Failed to load models: ${error.toString()}',
              ),
              enabled: false,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => modelsNotifier.fetchModels(),
            tooltip: 'Retry loading models',
          ),
        ],
      ),
    );
  }
  
  void _showSettingsDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Settings'),
        content: const Text('Settings dialog coming soon...'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
