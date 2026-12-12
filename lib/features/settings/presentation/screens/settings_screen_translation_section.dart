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
        'Lower is more consistent, higher more creative.',
        style: Theme.of(context).textTheme.bodySmall,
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
        "Each book's own language is detected; change it in the book's menu.",
        style: Theme.of(context).textTheme.bodySmall,
      ),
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


String _thousands(int value) =>
    value >= 1000 ? '${(value / 1000).toStringAsFixed(value % 1000 == 0 ? 0 : 1)}k' : '$value';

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
    String k(int tokens) => tokens >= 1000000
        ? '${tokens ~/ 1000000}M'
        : '${tokens ~/ 1000}k';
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
        Text(
          "Your model's context window or lower.",
          style: small,
        ),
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
              ? 'About ${_thousands(settings.batchAnswerTokens)} tokens of '
                    'translation per batch: the context length is too small '
                    'for more. Untranslated batches are split again to fit.'
              : 'About how much translation one batch asks for. Long '
                    'answers are where models start leaving paragraphs out. '
                    'Untranslated batches are split again to fit.',
          style: small,
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Translate in one long conversation'),
          subtitle: const Text(
            'Keeps earlier batches in context for consistent names and voice. '
            'Needs tool calling.',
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
