part of 'settings_screen.dart';

Widget buildTranslationOptionsSection(
  BuildContext context,
  WidgetRef ref,
  double temperature,
  String targetLanguage,
) {
  return _SectionCard(
    title: 'Translation Options',
    children: [
      // Temperature and the rest of the sampling have their own page,
      // which shows only what the provider takes.
      ListTile(
        key: const Key('settings-sampling'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Sampling'),
        subtitle: Text(switch (samplingSummary(
          temperature,
          ref.watch(aiSamplingProvider),
          ref.watch(currentAiProviderProvider).backend,
        )) {
          '' => 'Chosen by the provider',
          final summary => summary,
        }),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const SamplingPage())),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: translationLanguageChoice(targetLanguage),
        decoration: const InputDecoration(
          labelText: 'Translation language',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final (code, name) in translationLanguages)
            DropdownMenuItem(value: code, child: Text(name)),
        ],
        onChanged: (value) {
          if (value != null) {
            ref.read(targetLanguageProvider.notifier).state = value;
          }
        },
      ),
      const SizedBox(height: 4),
      Text(
        "Each book's own language is detected; change it in the book's settings.",
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<Honorifics>(
        key: const Key('settings-honorifics'),
        isExpanded: true,
        initialValue: ref.watch(honorificsDefaultProvider),
        decoration: const InputDecoration(
          labelText: 'Honorifics (Japanese and Korean)',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final h in Honorifics.values)
            DropdownMenuItem(
              value: h,
              child: Text('${h.label} (${h.example})'),
            ),
        ],
        onChanged: (value) {
          if (value != null) {
            ref.read(honorificsDefaultProvider.notifier).set(value);
          }
        },
      ),
      const SizedBox(height: 4),
      Text(
        'A series can have its own choice, in its menu in the library. '
        'Chapters already translated stay as they are.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      const ReadsOnSwitch(),
    ],
  );
}

/// The languages books can be translated into: every known language but
/// plain Chinese, which is offered as Simplified and Traditional.
final List<(String, String)> translationLanguages = [
  for (final language in Languages.all)
    if (language.$1 != 'zh') language,
];

/// [code] as one of [translationLanguages], English when it is none.
String translationLanguageChoice(String code) {
  final normalized = Languages.normalize(code);
  final chosen = normalized == 'zh' ? 'zh-CN' : normalized;
  return translationLanguages.any((l) => l.$1 == chosen)
      ? chosen
      : Languages.english;
}

String _thousands(int value) => value >= 1000
    ? '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}k'
    : '$value';

/// How batches share context: one long cached conversation per book, or
/// each batch on its own.
class _TranslationContextSection extends ConsumerWidget {
  const _TranslationContextSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(translationContextSettingsProvider);
    final notifier = ref.read(translationContextSettingsProvider.notifier);
    final small = Theme.of(context).textTheme.bodySmall;
    final stop = contextLengthStops.indexOf(
      nearestContextLength(settings.contextLength),
    );
    String k(int tokens) =>
        tokens >= 1000000 ? '${tokens ~/ 1000000}M' : '${tokens ~/ 1000}k';
    return _SectionCard(
      title: 'Context',
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Context length', style: TextStyle(fontSize: 16)),
            ),
            Text(
              '${k(settings.contextLength)} tokens',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        Slider(
          value: stop.toDouble(),
          min: 0,
          max: (contextLengthStops.length - 1).toDouble(),
          divisions: contextLengthStops.length - 1,
          label: k(contextLengthStops[stop]),
          onChanged: (v) => notifier.update(
            settings.copyWith(contextLength: contextLengthStops[v.round()]),
          ),
        ),
        Text("Your model's context window or lower.", style: small),
        const SizedBox(height: 4),
        Text(
          '${k(BatchSizing.thinkingTokens(settings.contextLength))} tokens '
          'are left for thinking.',
          style: small,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(
              child: Text('Max batch size', style: TextStyle(fontSize: 16)),
            ),
            Text(
              '${_thousands(settings.maxBatchTokens)} tokens',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        Slider(
          value: BatchSizing.batchTokenStops
              .indexOf(settings.maxBatchTokens)
              .clamp(0, BatchSizing.batchTokenStops.length - 1)
              .toDouble(),
          min: 0,
          max: (BatchSizing.batchTokenStops.length - 1).toDouble(),
          divisions: BatchSizing.batchTokenStops.length - 1,
          label: _thousands(settings.maxBatchTokens),
          onChanged: (v) => notifier.update(
            settings.copyWith(
              maxBatchTokens: BatchSizing.batchTokenStops[v.round()],
            ),
          ),
        ),
        Text(
          settings.batchAnswerTokens < settings.maxBatchTokens
              ? 'About ${_thousands(settings.batchAnswerTokens)} tokens: '
                    'the context length allows no more.'
              : 'Longer answers are where models start leaving '
                    'paragraphs out.',
          style: small,
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Translate in one long conversation'),
          subtitle: const Text(
            'Keeps names and voice consistent. Needs tool calling.',
          ),
          value: settings.longContext,
          onChanged: (v) => notifier.update(settings.copyWith(longContext: v)),
        ),
        if (settings.longContext) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<SessionSeed>(
            isExpanded: true,
            initialValue: settings.seed,
            decoration: const InputDecoration(
              labelText: 'A new conversation starts with',
              helperText:
                  'Each run starts one, from the text with your corrections.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(
                value: SessionSeed.none,
                child: Text('Only the rules and glossary'),
              ),
              DropdownMenuItem(
                value: SessionSeed.english,
                child: Text('The translation of recent batches'),
              ),
              DropdownMenuItem(
                value: SessionSeed.pairs,
                child: Text('Original and translation of recent batches'),
              ),
            ],
            onChanged: (v) {
              if (v != null) notifier.update(settings.copyWith(seed: v));
            },
          ),
          if (settings.seed != SessionSeed.none) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Recent batches to include')),
                DropdownButton<int>(
                  value: settings.seedBatches.clamp(1, 6),
                  items: [
                    for (var i = 1; i <= 6; i++)
                      DropdownMenuItem(value: i, child: Text('$i')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      notifier.update(settings.copyWith(seedBatches: v));
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}
