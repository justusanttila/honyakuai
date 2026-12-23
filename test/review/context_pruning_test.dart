import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/session/context_pruning.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

void main() {
  // 250 characters is 100 estimated tokens.
  mpa.ChatMessage msg(String role, int tokens) =>
      mpa.ChatMessage(role: role, content: 'x' * (tokens * 5 ~/ 2));

  /// A system message of 100 tokens and [groups] groups of 200 tokens each.
  ({List<mpa.ChatMessage> messages, List<int> starts}) conversation(int groups) {
    final messages = [msg('system', 100)];
    final starts = <int>[];
    for (var i = 0; i < groups; i++) {
      starts.add(messages.length);
      messages
        ..add(msg('user', 100))
        ..add(msg('assistant', 100));
    }
    return (messages: messages, starts: starts);
  }

  test('nothing is dropped while the conversation fits', () {
    final c = conversation(4); // 900 tokens
    final fitted = ContextPruner.fit(
      messages: c.messages,
      groupStarts: c.starts,
      limit: 1000,
      incoming: 100,
    );
    expect(fitted.pruned, isFalse);
    expect(fitted.messages, same(c.messages));
    expect(fitted.tokens, 900);
  });

  test('past the limit, the oldest groups go in one chunk and the system message stays', () {
    final c = conversation(4); // 900 tokens
    final fitted = ContextPruner.fit(
      messages: c.messages,
      groupStarts: c.starts,
      limit: 1000,
      incoming: 200,
    );
    // Down to 60% of the limit: 100 (system) + 200 (one group) + 200 new.
    expect(fitted.droppedGroups, 3);
    expect(fitted.messages.first, same(c.messages.first));
    expect(fitted.messages.sublist(1), c.messages.sublist(7));
    expect(fitted.tokens, 300);
  });

  test('after a prune the next requests fit again without another prune', () {
    final c = conversation(4);
    var messages = c.messages;
    var starts = c.starts;
    var prunes = 0;
    for (var i = 0; i < 6; i++) {
      final fitted = ContextPruner.fit(
        messages: messages,
        groupStarts: starts,
        limit: 2000,
        incoming: 200,
      );
      if (fitted.pruned) prunes++;
      messages = [...fitted.messages, msg('user', 100), msg('assistant', 100)];
      starts = [for (var k = 1; k < messages.length; k += 2) k];
    }
    expect(prunes, lessThanOrEqualTo(1));
  });

  test('a conversation too big for the limit keeps only the system message', () {
    final c = conversation(3);
    final fitted = ContextPruner.fit(
      messages: c.messages,
      groupStarts: c.starts,
      limit: 400,
      incoming: 350,
    );
    expect(fitted.messages, [c.messages.first]);
    expect(fitted.droppedGroups, 3);
  });

  test('a small context keeps the newest group even when the new text takes '
      'the whole target', () {
    final c = conversation(4); // 900 tokens
    final fitted = ContextPruner.fit(
      messages: c.messages,
      groupStarts: c.starts,
      limit: 1000,
      incoming: 500,
    );
    expect(fitted.droppedGroups, 3);
    expect(fitted.messages, [c.messages.first, ...c.messages.sublist(7)]);
  });

  test('long tool results are left out oldest first, and only as many as '
      'needed', () {
    mpa.ChatMessage read(String id) => mpa.ChatMessage.toolResult(
        toolCallId: id, content: 'x' * 1000); // 400 tokens
    final messages = [
      msg('system', 100),
      msg('user', 100),
      read('a'),
      read('b'),
      msg('assistant', 100),
      read('c'),
    ];
    expect(
      ContextPruner.shedResults(messages: messages, limit: 2000, incoming: 100),
      same(messages),
    );
    final shed = ContextPruner.shedResults(
        messages: messages, limit: 1500, incoming: 100);
    expect([for (final m in shed) if (m.toolCallId != null) m.content],
        [ContextPruner.shedNote, ContextPruner.shedNote, 'x' * 1000]);
    expect([for (final m in shed) m.toolCallId],
        [null, null, 'a', 'b', null, 'c']);
    expect(shed[4], same(messages[4]));
  });

  test('the provider\'s token count corrects the estimate', () {
    final c = conversation(2); // estimated 500
    final fitted = ContextPruner.fit(
      messages: c.messages,
      groupStarts: c.starts,
      limit: 1000,
      incoming: 100,
      knownTokens: 1000, // really twice as big
    );
    expect(fitted.pruned, isTrue);
  });

  test('the answer gets what the prompt leaves', () {
    expect(ContextPruner.outputRoom(limit: 128000, promptTokens: 9000, wanted: 16000), 16000);
    expect(ContextPruner.outputRoom(limit: 16000, promptTokens: 9000, wanted: 16000), 7000);
    expect(ContextPruner.outputRoom(limit: 16000, promptTokens: 15900, wanted: 16000), 1024);
    expect(ContextPruner.outputReserve(16000, 16000), 5333);
  });

  test('the slider snaps to an offered length', () {
    expect(nearestContextLength(150000), 160000);
    expect(nearestContextLength(1000), 16000);
    expect(contextLengthStops.first, 16000);
  });
}
