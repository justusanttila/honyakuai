import 'dart:async';
import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/language/honorifics.dart';
import '../../../../core/language/languages.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import 'package:speech_input/speech_input.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import '../../../ai/domain/services/ai_service.dart' show AIProvider;
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../dictation/dictation_beta.dart';
import '../../../dictation/dictation_providers.dart';
import '../../../dictation/domain/dictation_settings.dart';
import '../../../listening/presentation/voice_menu.dart';
import '../../../library_chat/domain/library_chat_files.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../../translation/domain/session/batch_sizing.dart';
import '../../../translation/presentation/providers/novel_search.dart';
import '../../../translation/presentation/providers/translation_queue_provider.dart';
import '../../../translation/domain/session/context_pruning.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../../../services/background_work.dart';
import '../backup_actions.dart';
import '../report_ai_content.dart';
import '../about_honyakuai.dart';
import '../sampling_page.dart';
import '../widgets/menu_search_field.dart';
import '../widgets/menu_search_list.dart';
import '../widgets/service_key_field.dart';
import '../../../account/account_providers.dart';
import '../../../account/account_switching.dart';
import '../../../account/domain/cloud_config.dart';
import '../../../reader/presentation/next_chapter.dart';
import '../../../account/presentation/account_card.dart';
import '../../../../core/presentation/card_actions.dart';
import '../../../../core/presentation/app_snack_bar.dart';

part 'settings_screen_ai_section.dart';
part 'settings_screen_speaking_section.dart';
part 'settings_screen_translation_section.dart';
part 'settings_screen_data_section.dart';

/// How wide the settings column gets on wide windows.
const settingsMaxWidth = 760.0;

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final aiProvider = ref.watch(currentAiProviderProvider);
    final selectedModel = ref.watch(selectedModelProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final temperature = ref.watch(aiTemperatureProvider);
    final targetLanguage = ref.watch(targetLanguageProvider);

    final isLocalProvider = aiProvider.backend == null;
    final keyOptional = !aiProvider.requiresApiKey;

    final apiKeyController = useTextEditingController();
    final apiKeyInitialized = useRef(false);
    useEffect(() {
      if (!apiKeyInitialized.value) {
        apiKeyController.text = ref.read(apiKeyProvider) ?? '';
        apiKeyInitialized.value = true;
      }
      return null;
    }, const []);
    // Choosing another provider brings in its own key.
    ref.listen<String?>(apiKeyProvider, (_, next) {
      if ((next ?? '') != apiKeyController.text) {
        apiKeyController.text = next ?? '';
      }
    });

    // Wide windows keep the settings to a readable column.
    final padding = EdgeInsets.symmetric(
      vertical: 16,
      horizontal: max(
        16,
        (MediaQuery.sizeOf(context).width - settingsMaxWidth) / 2,
      ),
    );

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          actions: [
            IconButton(
              key: const Key('settings-guide'),
              tooltip: 'Guide',
              icon: const Icon(Icons.help_outline),
              onPressed: openHonyakuaiGuide,
            ),
            IconButton(
              key: const Key('settings-about'),
              tooltip: 'About HonyakuAI',
              icon: const Icon(Icons.info_outline),
              onPressed: () => showAboutHonyakuAI(context),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(key: Key('settings-tab-ai'), text: 'AI'),
              Tab(key: Key('settings-tab-app'), text: 'App & Data'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // What the model is and how it translates.
            ListView(
              key: const PageStorageKey('settings-ai'),
              padding: padding,
              children: [
                buildProviderModelSection(
                  context,
                  ref,
                  selectedModel,
                  availableModels,
                  apiKeyField: buildApiKeyField(
                    ref,
                    apiKeyController,
                    isLocalProvider,
                    keyOptional: keyOptional,
                  ),
                ),
                const SizedBox(height: 16),
                buildTranslationOptionsSection(
                  context,
                  ref,
                  temperature,
                  targetLanguage,
                ),
                const SizedBox(height: 16),
                const _TranslationContextSection(),
                // Its one option, the 18+ sites, isn't offered in a store
                // build (storeBuildProvider).
                if (!ref.watch(storeBuildProvider)) ...[
                  const SizedBox(height: 16),
                  const _FindNovelSection(),
                ],
              ],
            ),
            // The app itself, the account and the data on this device.
            ListView(
              key: const PageStorageKey('settings-app'),
              padding: padding,
              children: [
                const _AppearanceSection(),
                const SizedBox(height: 16),
                if (dictationInBuild) ...[
                  const _SpeakingSection(),
                  const SizedBox(height: 16),
                ],
                if (BackgroundWork.instance.isSupported) ...[
                  const _BackgroundWorkSection(),
                  const SizedBox(height: 16),
                ],
                if (ref.watch(cloudConfiguredProvider)) ...[
                  const AccountCard(),
                  const SizedBox(height: 16),
                ],
                const _BackupSection(),
                const SizedBox(height: 16),
                const _DeleteDataSection(),
              ],
            ),
          ],
        ),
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
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Light, dark, or the same as the system.
class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return _SectionCard(
      title: 'Appearance',
      children: [
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(
              value: ThemeMode.system,
              label: Text('System'),
              icon: Icon(Icons.brightness_auto),
            ),
            ButtonSegment(
              value: ThemeMode.light,
              label: Text('Light'),
              icon: Icon(Icons.light_mode),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              label: Text('Dark'),
              icon: Icon(Icons.dark_mode),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (selection) =>
              ref.read(themeModeProvider.notifier).state = selection.first,
        ),
      ],
    );
  }
}

/// The library chat's options.
class _FindNovelSection extends ConsumerWidget {
  const _FindNovelSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _SectionCard(
      title: 'Library chat',
      children: [
        SwitchListTile(
          key: const Key('settings-novel-search-r18'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Include 18+ sites'),
          subtitle: const Text('Also search Nocturne, Moonlight and Midnight.'),
          value: ref.watch(novelSearchIncludeR18Provider),
          onChanged: (value) =>
              ref.read(novelSearchIncludeR18Provider.notifier).set(value),
        ),
      ],
    );
  }
}

/// Lets background work, and with it Android's notification, be turned
/// off. Only shown on phones; desktops keep running anyway.
class _BackgroundWorkSection extends StatefulWidget {
  const _BackgroundWorkSection();

  @override
  State<_BackgroundWorkSection> createState() => _BackgroundWorkSectionState();
}

class _BackgroundWorkSectionState extends State<_BackgroundWorkSection> {
  final _work = BackgroundWork.instance;
  late Future<bool> _allowed = _work.notificationsAllowed();
  late Future<bool> _unrestricted = _work.batteryUnrestricted();

  @override
  Widget build(BuildContext context) {
    final problem = _work.problem;
    return _SectionCard(
      title: 'Background',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keep working in the background'),
          subtitle: const Text(
            'Runs and imports go on with the screen off, with a notification.',
          ),
          value: _work.enabled,
          onChanged: (value) async {
            await _work.setEnabled(value);
            if (mounted) setState(() {});
          },
        ),
        FutureBuilder<bool>(
          future: _allowed,
          builder: (context, snapshot) {
            if (snapshot.data != false) return const SizedBox.shrink();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications_off_outlined),
              title: const Text('Notifications are off'),
              subtitle: const Text(
                'Run progress and finish notices are hidden.',
              ),
              trailing: TextButton(
                onPressed: () async {
                  await _work.requestNotifications();
                  if (mounted) {
                    setState(() => _allowed = _work.notificationsAllowed());
                  }
                },
                child: const Text('Allow'),
              ),
            );
          },
        ),
        FutureBuilder<bool>(
          future: _unrestricted,
          builder: (context, snapshot) {
            if (snapshot.data != false) return const SizedBox.shrink();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.battery_alert_outlined),
              title: const Text('Battery saving can cut runs short'),
              subtitle: const Text('Android may stop runs in the background.'),
              trailing: TextButton(
                onPressed: () async {
                  await _work.requestBatteryUnrestricted();
                  if (mounted) {
                    setState(() => _unrestricted = _work.batteryUnrestricted());
                  }
                },
                child: const Text('Allow'),
              ),
            );
          },
        ),
        if (problem != null && !problem.startsWith('Notifications are off'))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              problem,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}

// ── Language option lists ─────────────────────────────────────────────────────
