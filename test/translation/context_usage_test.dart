import 'package:flutter_test/flutter_test.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';

void main() {
  test('a chat meter prefers the provider count and stores it', () {
    final meter = ChatContextMeter();
    expect(meter.used(() => 500), 500);
    expect(meter.reported, isFalse);

    meter.record(12000, cacheRead: 9000);
    expect(meter.used(() => 500), 12000);
    final state = meter.chatState(used: 12000, turns: 3);

    final usage = ContextUsage.fromChatState(
      '{"contextTokens":12000,"contextReported":true,"lastCacheRead":9000,"turns":3}',
      limit: 128000,
    )!;
    expect(usage.used, 12000);
    expect(usage.reported, isTrue);
    expect(usage.remembered, 3);
    expect(usage.cachedShare, closeTo(0.75, 0.001));

    final restored = ChatContextMeter()..restore(state);
    expect(restored.used(() => 1), 12000);

    meter.invalidate();
    expect(meter.used(() => 700), 700);
  });

  test('a chat saved without a count is estimated from its length', () {
    final usage = ContextUsage.fromChatState(
      '{}',
      limit: 16000,
      messageChars: 30000,
    )!;
    expect(usage.used, 10000);
    expect(usage.reported, isFalse);
    expect(ContextUsage.fromChatState('{}', limit: 16000), isNull);
  });

  test('share is capped and pruning target follows the limit', () {
    const usage = ContextUsage(used: 200000, limit: 128000);
    expect(usage.share, 1.0);
    expect(usage.keptAfterPruning, 76800);
  });

  test('token counts read short', () {
    expect(formatTokens(950), '950');
    expect(formatTokens(1250), '1.3k');
    expect(formatTokens(45200), '45k');
    expect(formatTokens(1000000), '1M');
  });

  test('a turn without an output count counts its reply', () {
    final reported = mpa.ToolTurn(
      text: 'Done.',
      inputTokens: 1000,
      outputTokens: 40,
    );
    expect(turnOutputTokens(reported), 40);
    expect(turnContextTokens(reported), 1040);

    final call = mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: 'c1',
          name: 'submit_translation',
          arguments: {
            'pages': ['The rain had not stopped since morning.'],
          },
        ),
      ],
      inputTokens: 1000,
    );
    final counted = turnOutputTokens(call);
    expect(counted, greaterThan(10));
    expect(counted, lessThan(40));
    expect(turnContextTokens(call), 1000 + counted);

    // Without a prompt count the whole conversation is estimated instead.
    expect(turnContextTokens(mpa.ToolTurn(text: 'Hi')), isNull);
  });

  test(
    'written tokens leave out thinking and never pass the reported total',
    () {
      final call = mpa.ToolCall(
        id: 'c1',
        name: 'submit_translation',
        arguments: {
          'pages': ['The rain had not stopped since morning.'],
        },
      );
      final written = countWrittenTokens(mpa.ToolTurn(toolCalls: [call]));
      expect(written, greaterThan(5));

      // A model that thought first: the thinking is not part of the answer,
      // and the provider's total holds both.
      final thinking = 'Let me consider how to render this line. ' * 20;
      final thought = mpa.ToolTurn(
        thinking: thinking,
        toolCalls: [call],
        outputTokens: written + 400,
      );
      expect(countWrittenTokens(thought), written);

      // A provider that counts fewer tokens than tiktoken: all of it was the
      // answer.
      final small = mpa.ToolTurn(toolCalls: [call], outputTokens: written - 2);
      expect(countWrittenTokens(small), written - 2);
    },
  );
}
