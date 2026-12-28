import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';

void main() {
  test(
    'models that come after the provider was changed are left out',
    () async {
      final answers = <Completer<List<String>>>[];
      final container = ProviderContainer(
        overrides: [
          availableModelsProvider.overrideWith(
            (ref) => ModelsNotifier(
              ref,
              fetch: (_, _) {
                answers.add(Completer());
                return answers.last.future;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(availableModelsProvider.notifier);
      List<String>? shown() => container.read(availableModelsProvider).value;
      container.read(aiProviderProvider.notifier).state = 'openai';
      container.read(apiKeyProvider.notifier).state = 'k';
      container.read(selectedModelProvider.notifier).state = 'mine';

      final old = notifier.fetchAndValidateModels();
      container.read(aiProviderProvider.notifier).state = 'openrouter';
      answers.single.complete(['old']);
      await old;
      expect(shown(), isEmpty);
      expect(container.read(selectedModelProvider), 'mine');

      final first = notifier.fetchModels();
      final second = notifier.fetchModels();
      answers[2].complete(['new']);
      expect(await second, isTrue);
      answers[1].completeError(StateError('too late'));
      expect(await first, isFalse);
      expect(shown(), ['new']);
    },
  );
}
