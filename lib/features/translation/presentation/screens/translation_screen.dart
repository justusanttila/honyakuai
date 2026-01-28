import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../providers/translation_state_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../widgets/file_input_section.dart';
import '../widgets/chapter_selection_widget.dart';
import '../widgets/cost_estimate_widget.dart';
import '../widgets/progress_indicator_widget.dart';
import '../widgets/action_buttons_widget.dart';
import '../../../glossary/presentation/widgets/glossary_editor_dialog.dart';

class TranslationScreen extends HookConsumerWidget {
  const TranslationScreen({super.key});
  
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final epubPath = useState<String?>(null);
    final yamlPath = useState<String?>(null);
    final selectedChapters = useState<Set<int>>({});
    final translationState = ref.watch(translationStateProvider);
    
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
            FileInputSection(
              epubPath: epubPath,
              yamlPath: yamlPath,
            ),
            const SizedBox(height: 16),
            
            // Chapter Selection
            if (epubPath.value != null)
              ChapterSelectionWidget(
                epubPath: epubPath.value!,
                selectedChapters: selectedChapters,
              ),
            const SizedBox(height: 16),
            
            // Cost Estimate
            if (selectedChapters.value.isNotEmpty)
              CostEstimateWidget(
                epubPath: epubPath.value!,
                selectedChapters: selectedChapters.value,
              ),
            const SizedBox(height: 16),
            
            // Progress Indicator
            const ProgressIndicatorWidget(),
            const SizedBox(height: 16),
            
            // Action Buttons
            ActionButtonsWidget(
              epubPath: epubPath,
              yamlPath: yamlPath,
              selectedChapters: selectedChapters,
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildApiKeyField(WidgetRef ref) {
    final apiKey = ref.watch(apiKeyProvider);
    
    return TextField(
      decoration: const InputDecoration(
        labelText: 'API Key',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.key),
      ),
      obscureText: true,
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
    
    return availableModels.when(
      data: (models) {
        if (models.isEmpty) {
          return const TextField(
            decoration: InputDecoration(
              labelText: 'Model',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.psychology),
              helperText: 'Enter API key to load models',
            ),
            enabled: false,
          );
        }
        
        return DropdownButtonFormField<String>(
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
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (_, __) => const Text('Failed to load models'),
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
