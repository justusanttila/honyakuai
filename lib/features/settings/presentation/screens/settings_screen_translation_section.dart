part of 'settings_screen.dart';

Widget buildTranslationOptionsSection(
  BuildContext context,
  WidgetRef ref,
  double temperature,
  String sourceLanguage,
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
        'Lower values produce more consistent output; higher values increase creativity.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: normalizeLanguageCode(
          sourceLanguage,
          _kSourceLanguages.map((e) => e.$1).toList(),
          fallback: 'ja',
        ),
        decoration: const InputDecoration(
          labelText: 'Source Language',
          border: OutlineInputBorder(),
        ),
        items: _kSourceLanguages
            .map(
              (pair) => DropdownMenuItem(
                value: pair.$1,
                child: Text(pair.$2),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) {
            ref.read(sourceLanguageProvider.notifier).state = value;
          }
        },
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: normalizeLanguageCode(
          targetLanguage,
          _kTargetLanguages.map((e) => e.$1).toList(),
          fallback: 'en',
        ),
        decoration: const InputDecoration(
          labelText: 'Target Language',
          border: OutlineInputBorder(),
        ),
        items: _kTargetLanguages
            .map(
              (pair) => DropdownMenuItem(
                value: pair.$1,
                child: Text(pair.$2),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) {
            ref.read(targetLanguageProvider.notifier).state = value;
          }
        },
      ),
    ],
  );
}

String normalizeLanguageCode(
  String code,
  List<String> valid, {
  required String fallback,
}) {
  return valid.contains(code) ? code : fallback;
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
          'The most the app sends and receives in one request. Set it to '
          'your model\'s context window or lower. When a conversation would '
          'pass it, the oldest batches are dropped in one go and the '
          'instructions always stay, so the requests in between still hit '
          'the prompt cache.',
          style: small,
        ),
        const SizedBox(height: 4),
        Text(
          'Books added from now on are split into batches of up to about '
          '${_thousands(BatchSizing.batchChars(settings.contextLength))} '
          'characters, and each request leaves '
          '${k(BatchSizing.thinkingTokens(settings.contextLength))} tokens '
          'for the model to think. Books already added keep their batches.',
          style: small,
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Translate in one long conversation'),
          subtitle: const Text(
            'Earlier batches and their translations stay in context, so names '
            'and voice stay consistent. Repeated context is cheap with prompt '
            'caching. Needs a model with tool calling.',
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
                child: Text('The English of recent batches'),
              ),
              DropdownMenuItem(
                value: SessionSeed.pairs,
                child: Text('Japanese and English of recent batches'),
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
