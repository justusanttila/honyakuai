import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/presentation/widgets/explain_sheet.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

/// Streams one queued answer per request, a few characters at a time.
class _TextBackend implements mpa.AiService {
  _TextBackend(this.answers);

  final List<String> answers;
  final List<List<mpa.ChatMessage>> requests = [];

  @override
  bool get supportsTools => false;

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async* {
    requests.add(switch (context) {
      mpa.MessagesContext(:final messages) => List.of(messages),
    });
    final answer = answers.removeAt(0);
    for (var i = 0; i < answer.length; i += 5) {
      yield mpa.StreamingChunk.text(
        answer.substring(i, (i + 5).clamp(0, answer.length)),
      );
    }
  }

  @override
  Future<String> generateText(
    mpa.AIContextResult context, {
    required String model,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async => '';

  @override
  Future<List<String>> fetchModels() async => const [];

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => throw UnimplementedError();
}

void main() {
  testWidgets('streams the explanation and answers a follow-up', (
    tester,
  ) async {
    final backend = _TextBackend([
      '**魔王** (maou) literally means demon king.',
      'Maou would keep the Japanese flavour.',
    ]);
    final ai = AIService(
      apiKey: 'x',
      provider: AIProvider.anthropic,
      model: 'test',
      backend: backend,
    );
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: const ['魔王が来た。'],
      translatedPages: const ['The Demon King came.'],
    );
    final explain = ExplainContext.fromDocument(
      doc,
      first: 1,
      selection: 'Demon King',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExplainSheet(
            explainer: PassageExplainer(ai: ai, context: explain),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('“Demon King”'), findsOneWidget);
    expect(find.text('魔王が来た。'), findsOneWidget);
    expect(find.textContaining('literally means demon king'), findsOneWidget);
    expect(backend.requests.single.last.content, contains('JA: 魔王が来た。'));

    await tester.enterText(
      find.byKey(const ValueKey('explain-question')),
      'Why not Maou?',
    );
    await tester.tap(find.byKey(const ValueKey('explain-send')));
    await tester.pumpAndSettle();

    expect(find.text('Why not Maou?'), findsOneWidget);
    expect(find.textContaining('Japanese flavour'), findsOneWidget);
    final second = backend.requests.last;
    expect(second.map((m) => m.role), ['system', 'user', 'assistant', 'user']);
    expect(second.last.content, 'Why not Maou?');
  });

  testWidgets('a follow-up moves to the top, its answer below it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final long = [
      for (var i = 0; i < 40; i++) 'Point $i about these words.',
    ].join('\n\n');
    final ai = AIService(
      apiKey: 'x',
      provider: AIProvider.anthropic,
      model: 'test',
      backend: _TextBackend([long, 'Short answer.', long]),
    );
    final explain = ExplainContext.fromDocument(
      BatchDocument(
        batchIndex: 1,
        sourcePages: const ['魔王が来た。'],
        translatedPages: const ['The Demon King came.'],
      ),
      first: 1,
      selection: 'Demon King',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExplainSheet(
            explainer: PassageExplainer(ai: ai, context: explain),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Reading the start of the answer, not its end.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();

    Future<void> ask(String question) async {
      await tester.enterText(
        find.byKey(const ValueKey('explain-question')),
        question,
      );
      await tester.tap(find.byKey(const ValueKey('explain-send')));
      await tester.pumpAndSettle();
    }

    await ask('Why not Maou?');
    final top = tester.getTopLeft(find.byType(ExplainSheet)).dy;
    expect(
      tester.getTopLeft(find.text('Why not Maou?')).dy - top,
      lessThan(60),
    );
    expect(
      tester.getBottomLeft(find.textContaining('Short answer.')).dy - top,
      lessThan(200),
    );

    // Also under a long answer, whose end is far below.
    await ask('Tell me more');
    expect(tester.getTopLeft(find.text('Tell me more')).dy - top, lessThan(60));
  });
}
