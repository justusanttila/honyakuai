import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/language/languages.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import '../../../ai/domain/services/ai_service.dart' show AIProvider;
import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../../translation/domain/session/batch_sizing.dart';
import '../../../translation/presentation/providers/novel_search.dart';
import '../../../translation/presentation/providers/translation_queue_provider.dart';
import '../../../translation/domain/session/context_pruning.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/background_work.dart';
import '../app_update.dart';
import '../backup_actions.dart';
import '../report_ai_content.dart';
import '../licenses_page.dart';
import '../widgets/menu_search_field.dart';
import '../../../account/domain/cloud_config.dart';
import '../../../account/presentation/account_card.dart';
import '../../../../core/presentation/app_snack_bar.dart';

part 'settings_screen_ai_section.dart';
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

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        // Wide windows keep the settings to a readable column.
        padding: EdgeInsets.symmetric(
          vertical: 16,
          horizontal: max(
            16,
            (MediaQuery.sizeOf(context).width - settingsMaxWidth) / 2,
          ),
        ),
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
          const SizedBox(height: 16),

          const _AppearanceSection(),
          const SizedBox(height: 16),

          const _FindNovelSection(),
          const SizedBox(height: 16),

          if (BackgroundWork.instance.isSupported) ...[
            const _BackgroundWorkSection(),
            const SizedBox(height: 16),
          ],

          if (ref.watch(cloudConfiguredProvider)) ...[
            const AccountCard(),
            const SizedBox(height: 16),
          ],

          buildImportExportSection(context, ref),
          const SizedBox(height: 16),
          const _SectionCard(title: 'Updates', children: [UpdateTile()]),
          const SizedBox(height: 16),
          const _DiagnosticsSection(),
          const SizedBox(height: 16),
          const _AboutSection(),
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

/// Find a novel's options.
class _FindNovelSection extends ConsumerWidget {
  const _FindNovelSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _SectionCard(
      title: 'Find a novel',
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
            'Translation runs and Syosetu imports keep going with the '
            'screen off or another app open. Shows a notification while '
            'they run, and another when they finish.',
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
                'Android hides the progress notification and the notice '
                'when a run finishes.',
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
              subtitle: const Text(
                'Android may drop the connection of a run in the '
                'background. Let HonyakuAI run without battery limits.',
              ),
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

/// Lets the log be copied, to see why a run failed with nobody watching.
class _DiagnosticsSection extends StatelessWidget {
  const _DiagnosticsSection();

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Diagnostics',
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.description_outlined),
          title: const Text('App log'),
          subtitle: Text(
            'What the app did, including errors from translation runs. '
            'API keys are masked.'
            '${LogFile.instance.path == null ? '' : '\n${LogFile.instance.path}'}',
          ),
          trailing: TextButton(
            onPressed: () async {
              final log = await LogFile.instance.read();
              await Clipboard.setData(ClipboardData(text: log));
              if (context.mounted) {
                Snacks.of(context).success(
                  log.isEmpty
                      ? 'The log is empty'
                      : 'Copied ${(log.length / 1000).round()}k characters of log',
                );
              }
            },
            child: const Text('Copy log'),
          ),
        ),
      ],
    );
  }
}

/// The licences of the app, its font and the packages it is built with.
class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'About',
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.gavel_outlined),
          title: const Text('Licenses'),
          subtitle: const Text(
            'Honyaku AI\'s license and those of the software it is built with.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => LicensesPage.open(context),
        ),
      ],
    );
  }
}

// ── Language option lists ─────────────────────────────────────────────────────
