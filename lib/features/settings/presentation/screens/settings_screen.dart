import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../../translation/domain/session/context_pruning.dart';
import '../../../translation/domain/session/translation_context_settings.dart';

part 'settings_screen_ai_section.dart';
part 'settings_screen_translation_section.dart';
part 'settings_screen_data_section.dart';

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
          buildApiKeySection(
            ref,
            apiKeyController,
            isLocalProvider,
          ),
          const SizedBox(height: 16),

          buildProviderModelSection(
            context,
            ref,
            aiProvider,
            selectedModel,
            availableModels,
          ),
          const SizedBox(height: 16),

          buildTranslationOptionsSection(
            context,
            ref,
            temperature,
            sourceLanguage,
            targetLanguage,
          ),
          const SizedBox(height: 16),

          const _TranslationContextSection(),
          const SizedBox(height: 16),

          buildImportExportSection(context, ref),
        ],
      ),
    );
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
