import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/account/domain/time_limit_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final url = Uri.parse('https://cloud.test/rpc');

  testWidgets('a request that gets no answer is given up on', (tester) async {
    final client = TimeLimitClient(
      MockClient.streaming((_, _) => Completer<http.StreamedResponse>().future),
    );
    Object? error;
    unawaited(
      client.get(url).then<void>((_) {}, onError: (Object e) => error = e),
    );
    await tester.pump(const Duration(seconds: 29));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(error, isA<TimeoutException>());
  });

  testWidgets('an answer that stops halfway is given up on', (tester) async {
    final body = StreamController<List<int>>();
    final client = TimeLimitClient(
      MockClient.streaming(
        (_, _) async => http.StreamedResponse(body.stream, 200),
      ),
    );
    Object? error;
    unawaited(
      client.get(url).then<void>((_) {}, onError: (Object e) => error = e),
    );
    await tester.pump();
    body.add([1]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    body.add([2]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    expect(error, isNull, reason: 'it still comes');
    await tester.pump(const Duration(seconds: 11));
    expect(error, isA<TimeoutException>());
  });

  testWidgets('a large upload gets longer', (tester) async {
    final answer = Completer<http.StreamedResponse>();
    final client = TimeLimitClient(
      MockClient.streaming((_, _) => answer.future),
    );
    int? status;
    unawaited(
      client
          .post(url, body: List.filled(1024 * 1024, 0))
          .then((response) => status = response.statusCode),
    );
    await tester.pump(const Duration(minutes: 2));
    answer.complete(http.StreamedResponse(const Stream.empty(), 200));
    await tester.pump(const Duration(seconds: 1));
    expect(status, 200);
  });
}
