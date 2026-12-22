import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/providers/project_provider.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';

class ActionButtonsWidget extends HookConsumerWidget {
  final ValueNotifier<Set<int>> selectedChapters;

  /// On a phone the button sits in a bar pinned under the chapter list.
  final bool compact;

  const ActionButtonsWidget({
    super.key,
    required this.selectedChapters,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translationState = ref.watch(translationStateProvider);
    final apiKey = ref.watch(apiKeyProvider);
    final aiProvider = ref.watch(currentAiProviderProvider);
    final availableModels = ref.watch(availableModelsProvider);
    final epubPath = ref.watch(epubPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);

    final bookId = ref.watch(currentBookIdProvider);

    // Another book's run leaves this one free to queue chapters behind it.
    final run = ref.watch(activeRunProvider);
    final runningElsewhere = run != null && run.bookId != bookId;

    final requiresApiKey = aiProvider.requiresApiKey;
    final hasModels = availableModels.maybeWhen(
      data: (models) => models.isNotEmpty,
      orElse: () => false,
    );
    final canStart =
        epubPath != null &&
        epubPathValid &&
        selectedChapters.value.isNotEmpty &&
        (!requiresApiKey || (apiKey != null && apiKey.isNotEmpty)) &&
        hasModels;
    final isTranslatingNow =
        !runningElsewhere &&
        translationState.maybeWhen(
          translating: (_, _, _, _, _) => true,
          orElse: () => false,
        );
    final isBusy = translationState.maybeWhen(
      loading: (_) => true,
      translating: (_, _, _, _, _) => true,
      orElse: () => false,
    );
    final validation =
        !canStart &&
            translationState.maybeWhen(idle: () => true, orElse: () => false)
        ? Text(
            _getValidationMessage(ref),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
            textAlign: TextAlign.center,
          )
        : null;

    if (compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (validation != null) ...[validation, const SizedBox(height: 6)],
          _primaryButton(
            context,
            ref,
            padding: 14,
            isTranslatingNow: isTranslatingNow,
            runningElsewhere: runningElsewhere,
            canStart: canStart,
            isBusy: isBusy,
          ),
        ],
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _primaryButton(
              context,
              ref,
              padding: 16,
              isTranslatingNow: isTranslatingNow,
              runningElsewhere: runningElsewhere,
              canStart: canStart,
              isBusy: isBusy,
            ),
            if (validation != null) ...[const SizedBox(height: 8), validation],
          ],
        ),
      ),
    );
  }

  /// Start, Stop, or (while another book is being translated) Add to queue.
  Widget _primaryButton(
    BuildContext context,
    WidgetRef ref, {
    required double padding,
    required bool isTranslatingNow,
    required bool runningElsewhere,
    required bool canStart,
    required bool isBusy,
  }) {
    if (runningElsewhere) {
      return FilledButton.icon(
        icon: const Icon(Icons.playlist_add),
        label: const Text('Add to queue'),
        style: FilledButton.styleFrom(padding: EdgeInsets.all(padding)),
        onPressed: canStart ? () => _addToQueue(context, ref) : null,
      );
    }
    final stop = _startStopButton(
      context,
      ref,
      padding: padding,
      isTranslatingNow: isTranslatingNow,
      canStart: canStart,
      isBusy: isBusy,
      short: isTranslatingNow && canStart,
    );
    // This book runs: chapters chosen now wait in the queue behind the run.
    if (isTranslatingNow && canStart) {
      return Row(
        children: [
          Expanded(child: stop),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              key: const Key('queue-selection-while-running'),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Add to queue'),
              style: FilledButton.styleFrom(padding: EdgeInsets.all(padding)),
              onPressed: () => _addToQueue(context, ref),
            ),
          ),
        ],
      );
    }
    return stop;
  }

  Widget _startStopButton(
    BuildContext context,
    WidgetRef ref, {
    required double padding,
    required bool isTranslatingNow,
    required bool canStart,
    required bool isBusy,
    bool short = false,
  }) {
    return FilledButton.icon(
      icon: Icon(isTranslatingNow ? Icons.stop : Icons.play_arrow),
      label: Text(
        isTranslatingNow
            ? (short ? 'Stop' : 'Stop translation')
            : 'Start translation',
      ),
      style: FilledButton.styleFrom(
        padding: EdgeInsets.all(padding),
        backgroundColor: isTranslatingNow
            ? Theme.of(context).colorScheme.error
            : null,
      ),
      onPressed: isTranslatingNow
          ? () =>
                ref.read(translationStateProvider.notifier).cancelTranslation()
          : ((!isBusy && canStart) ? () => _startTranslation(ref) : null),
    );
  }

  /// Queues the chosen chapters to run after the current translation.
  Future<void> _addToQueue(BuildContext context, WidgetRef ref) async {
    final bookId = ref.read(currentBookIdProvider);
    if (bookId == null) return;
    final snacks = Snacks.of(context);
    final chapters = selectedChapters.value.toList();
    await ref
        .read(translationQueueProvider.notifier)
        .add(bookId: bookId, chapterIndices: chapters);
    selectedChapters.value = {};
    snacks.success(
      'Queued ${chapters.length} '
      'chapter${chapters.length == 1 ? '' : 's'}. They are '
      'translated after the current run.',
    );
  }

  void _startTranslation(WidgetRef ref) {
    final epubPath = ref.read(epubPathProvider);
    // The project's glossary is used; a glossary file is added to it from
    // the project card, not read again for each run.
    ref
        .read(translationStateProvider.notifier)
        .startTranslation(
          epubPath: epubPath!,
          yamlPath: null,
          selectedChapterIndices: selectedChapters.value.toList(),
        );
  }

  String _getValidationMessage(WidgetRef ref) {
    final epubPath = ref.watch(epubPathProvider);
    final epubPathValid = ref.watch(epubPathValidProvider);
    if (epubPath == null) {
      return 'Please select an input file';
    }
    if (!epubPathValid) {
      return 'Input file not found. Please reselect the file';
    }
    if (selectedChapters.value.isEmpty) {
      return 'Please select at least one chapter';
    }
    return 'Please enter your API key';
  }
}
