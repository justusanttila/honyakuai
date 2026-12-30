import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/run/run_cost.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/progress_indicator_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

const _details = TranslationBatch.bookDetails(number: 1);

/// A batch of [chapters], as far as its cost goes.
class _Batch implements TranslationBatch {
  _Batch(this.chapterIndices);

  @override
  final Set<int> chapterIndices;

  @override
  bool get isBookDetails => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers a tool turn or a text with what [turn] and [chunks] give.
class _Backend extends mpa.MockAiService {
  _Backend({this.turn, this.chunks = const []});

  final mpa.ToolTurn Function()? turn;
  final List<mpa.StreamingChunk> chunks;

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async => turn!();

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => Stream.fromIterable(chunks);
}

AIService _service(mpa.AiService backend) => AIService(
  apiKey: 'key',
  provider: AIProvider.venice,
  model: 'm',
  backend: backend,
);

/// The costs heard while [body] runs.
Future<List<double?>> _heard(Future<void> Function() body) async {
  final costs = <double?>[];
  await withGenerationProgress((_, _, _) {}, body, onCost: costs.add);
  return costs;
}

class _Finished extends TranslationStateNotifier {
  _Finished(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker()) {
    state = const TranslationState.completed(
      totalBatches: 1,
      totalTime: Duration.zero,
    );
  }
}

void main() {
  group('what a run cost', () {
    test('is not known until the provider says', () {
      final cost = RunCost();
      expect(cost.text, isNull);
      cost.add(null, _Batch({0}));
      expect(cost.text, isNull);
    });

    test('of one chapter is the sum of its batches', () {
      final cost = RunCost()
        ..add(0.01, _Batch({0}))
        ..add(0.002, _Batch({0}));
      expect(cost.text, r'$0.012');
    });

    test('of several chapters also says how much each was, without the '
        'book details', () {
      final cost = RunCost()
        ..add(0.01, _details)
        ..add(0.02, _Batch({0, 1}))
        ..add(0.04, _Batch({2}));
      expect(cost.text, r'$0.07 ($0.02 a chapter)');
    });

    test('is a least amount when an answer broke off', () {
      final cost = RunCost()
        ..add(0.01, _Batch({0}))
        ..add(null, _Batch({0}));
      expect(cost.text, r'at least $0.01');
    });
  });

  group('a request says what it cost', () {
    Future<void> toolTurn(mpa.ToolTurn Function() turn) =>
        _service(_Backend(turn: turn)).runToolTurn(
          messages: [mpa.ChatMessage(role: 'user', content: 'Hi')],
          tools: const [],
          maxTokens: 100,
        );

    test('after a tool turn', () async {
      expect(
        await _heard(() => toolTurn(() => mpa.ToolTurn(text: 'a', cost: 0.5))),
        [0.5],
      );
    });

    test('also when its answer could not be used', () async {
      final costs = await _heard(
        () => expectLater(
          toolTurn(
            () => throw const mpa.MalformedToolArgumentsFailure(
              'cut off',
              context: {'cost': '0.25'},
            ),
          ),
          throwsA(isA<mpa.MalformedToolArgumentsFailure>()),
        ),
      );
      expect(costs, [0.25]);
    });

    test('after a streamed text', () async {
      final service = _service(
        _Backend(
          chunks: [
            mpa.StreamingChunk.text('Hello'),
            mpa.StreamingChunk.usage(promptTokens: 1, cost: 0.5),
          ],
        ),
      );
      final costs = await _heard(
        () => service.generateCompletion(
          messages: [
            {'role': 'user', 'content': 'Hi'},
          ],
          maxTokens: 100,
        ),
      );
      expect(costs, [0.5]);
    });
  });

  testWidgets("the finished run's card shows the cost", (tester) async {
    const path = '/books/slime.html';
    final stats = TranslationRunStats(
      duration: Duration.zero,
      sentTokens: 100,
      receivedTokens: 10,
      completedBatches: 1,
      totalBatches: 1,
      cost: RunCost()..add(0.0123, _Batch({0})),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          translationStateProvider.overrideWith((ref) => _Finished(ref)),
          isTranslatingProvider.overrideWith((ref) => false),
          generationActivityProvider.overrideWith((ref) => null),
          epubPathProvider.overrideWith((ref) => path),
          lastRunBookIdProvider.overrideWith((ref) => bookIdForPath(path)),
          lastTranslationRunStatsProvider.overrideWith((ref) => stats),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ProgressIndicatorWidget()),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(r'Cost: $0.0123'), findsOneWidget);
  });
}
