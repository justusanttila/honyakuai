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
