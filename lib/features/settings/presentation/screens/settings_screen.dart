import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final aiProvider = ref.watch(aiProviderProvider);
    final selectedModel = ref.watch(selectedModelProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final temperature = ref.watch(aiTemperatureProvider);
    final sourceLanguage = ref.watch(sourceLanguageProvider);
    final targetLanguage = ref.watch(targetLanguageProvider);

    final isLocalProvider = aiProvider == AIProviderType.kobolcpp ||
        aiProvider == AIProviderType.fakeai;

    // Stable API key controller – initialised once from the provider
    final apiKeyController = useTextEditingController();
    final apiKeyInitialized = useRef(false);
    useEffect(() {
      if (!apiKeyInitialized.value) {
        apiKeyController.text = ref.read(apiKeyProvider) ?? '';
        apiKeyInitialized.value = true;
      }
      return null;
    }, const []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── AI Configuration ────────────────────────────────────────────
          _SectionCard(
            title: 'AI Configuration',
            children: [
              // API Key
              TextField(
                controller: apiKeyController,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key),
                  hintText: isLocalProvider
                      ? 'Not required for local providers'
                      : null,
                ),
                obscureText: true,
                enabled: !isLocalProvider,
                onChanged: (value) {
                  ref.read(apiKeyProvider.notifier).state = value;
                },
              ),
              const SizedBox(height: 16),

              // Provider selector
              DropdownButtonFormField<AIProviderType>(
                initialValue: aiProvider,
                decoration: const InputDecoration(
                  labelText: 'AI Provider',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.cloud),
                ),
                items: AIProviderType.values.map((p) {
                  return DropdownMenuItem(
                    value: p,
                    child: Text(p.name.toUpperCase()),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    ref.read(aiProviderProvider.notifier).state = value;
                  }
                },
              ),
              const SizedBox(height: 16),

              // Model selector + reload button in the same row
              _buildModelSelector(context, ref, selectedModel, availableModels),
              const SizedBox(height: 24),

              // Temperature slider
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Temperature',
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                  Text(
                    temperature.toStringAsFixed(2),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Slider(
                value: temperature,
                min: 0.0,
                max: 1.0,
                divisions: 20,
                label: temperature.toStringAsFixed(2),
                onChanged: (value) {
                  ref.read(aiTemperatureProvider.notifier).state = value;
                },
              ),
              Text(
                'Lower values produce more consistent output; '
                'higher values increase creativity.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Language Settings ────────────────────────────────────────────
          _SectionCard(
            title: 'Languages',
            children: [
              DropdownButtonFormField<String>(
                initialValue: _normaliseLanguageCode(sourceLanguage,
                    _kSourceLanguages.map((e) => e.$1).toList(),
                    fallback: 'ja'),
                decoration: const InputDecoration(
                  labelText: 'Source Language',
                  border: OutlineInputBorder(),
                ),
                items: _kSourceLanguages.map((pair) {
                  return DropdownMenuItem(
                    value: pair.$1,
                    child: Text(pair.$2),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    ref.read(sourceLanguageProvider.notifier).state = value;
                  }
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _normaliseLanguageCode(targetLanguage,
                    _kTargetLanguages.map((e) => e.$1).toList(),
                    fallback: 'en'),
                decoration: const InputDecoration(
                  labelText: 'Target Language',
                  border: OutlineInputBorder(),
                ),
                items: _kTargetLanguages.map((pair) {
                  return DropdownMenuItem(
                    value: pair.$1,
                    child: Text(pair.$2),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    ref.read(targetLanguageProvider.notifier).state = value;
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Database ─────────────────────────────────────────────────────
          _SectionCard(
            title: 'Database',
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.delete_forever),
                label: const Text('Reset database (wipe all data)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _confirmResetDatabase(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Model selector (reload button in same row as dropdown) ──────────────

  Widget _buildModelSelector(BuildContext context, WidgetRef ref,
      String selectedModel, AsyncValue<List<String>> availableModels) {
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
            child: Center(
              child: reloadButton(tooltip: tooltip),
            ),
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

        // Auto-select first model if current is not in the list
        if (!models.contains(selectedModel)) {
          Future(() =>
              ref.read(selectedModelProvider.notifier).state = models.first);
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
            items: models.map((model) {
              return DropdownMenuItem(
                value: model,
                child: Text(model, overflow: TextOverflow.ellipsis),
              );
            }).toList(),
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

  // ── Database reset ────────────────────────────────────────────────────────

  Future<void> _confirmResetDatabase(
      BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Confirm Reset'),
        content: const Text(
            'This will delete all application data and cannot be undone. Continue?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Delete',
                  style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;
    if (!context.mounted) return;

    try {
      await AppDatabase.resetDatabase();
      ref.invalidate(databaseProvider);
      ref.read(databaseProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Database reset completed')));
      }
    } catch (e) {
      final msg = e.toString();
      if (context.mounted) {
        if (msg.contains('being used by another process') ||
            msg.contains('errno = 32')) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Database file is in use. Please restart the app to complete the reset.')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to reset database: $e')));
        }
      }
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// If [code] is not in [valid], return [fallback].
  String _normaliseLanguageCode(
      String code, List<String> valid, {required String fallback}) {
    return valid.contains(code) ? code : fallback;
  }
}

// ── Supporting widgets ────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

// ── Language option lists ─────────────────────────────────────────────────────

const _kSourceLanguages = [
  ('ja', 'Japanese'),
  ('zh-CN', 'Chinese (Simplified)'),
  ('zh-TW', 'Chinese (Traditional)'),
  ('ko', 'Korean'),
  ('es', 'Spanish'),
  ('fr', 'French'),
  ('de', 'German'),
  ('pt', 'Portuguese'),
  ('en', 'English'),
];

const _kTargetLanguages = [
  ('en', 'English'),
  ('ja', 'Japanese'),
  ('zh-CN', 'Chinese (Simplified)'),
  ('zh-TW', 'Chinese (Traditional)'),
  ('ko', 'Korean'),
  ('es', 'Spanish'),
  ('fr', 'French'),
  ('de', 'German'),
  ('pt', 'Portuguese'),
];
