import 'dart:async';

import 'package:http/http.dart' as http;

/// Gives up on a request to the cloud that gets no answer. A phone that
/// slept keeps connections the network has dropped since, and one of them
/// could hold a sync round, and every round after it, for many minutes
/// without an error. A request given up on fails with a [TimeoutException],
/// which sync takes for being offline and tries again.
class TimeLimitClient extends http.BaseClient {
  TimeLimitClient(this._inner, {this.limit = const Duration(seconds: 30)});

  final http.Client _inner;

  /// How long an answer may take to begin, and how long it may stand still
  /// once it has. A request that sends much gets longer ([_limitOf]).
  final Duration limit;

  /// The slowest upload waited for, in bytes a second.
  static const _slowestUpload = 8 * 1024;

  Duration _limitOf(http.BaseRequest request) =>
      limit + Duration(seconds: (request.contentLength ?? 0) ~/ _slowestUpload);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final answer = _inner.send(request);
    final http.StreamedResponse response;
    try {
      response = await answer.timeout(_limitOf(request));
    } on TimeoutException {
      // An answer that comes after all is let go with its connection.
      unawaited(
        answer.then<void>(
          (late) => late.stream.listen(null).cancel(),
          onError: (_) {},
        ),
      );
      throw TimeoutException('The cloud did not answer');
    }
    return http.StreamedResponse(
      _limited(response.stream),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  /// [body], failing once nothing of it came for [limit]. `Stream.timeout`
  /// would first wait for the dead connection to let go of its stream.
  Stream<List<int>> _limited(Stream<List<int>> body) {
    final limited = StreamController<List<int>>(sync: true);
    StreamSubscription<List<int>>? source;
    Timer? timer;
    void letGo() {
      timer?.cancel();
      unawaited(source?.cancel().catchError((_) {}));
    }

    void wait() {
      timer?.cancel();
      timer = Timer(limit, () {
        letGo();
        limited
          ..addError(TimeoutException('The cloud stopped answering'))
          ..close();
      });
    }

    limited
      ..onListen = () {
        wait();
        source = body.listen(
          (bytes) {
            wait();
            limited.add(bytes);
          },
          onError: limited.addError,
          onDone: () {
            timer?.cancel();
            limited.close();
          },
        );
      }
      ..onPause = () {
        timer?.cancel();
        source?.pause();
      }
      ..onResume = () {
        wait();
        source?.resume();
      }
      ..onCancel = letGo;
    return limited.stream;
  }

  @override
  void close() => _inner.close();
}
