import 'package:dio/dio.dart';

import '../account/domain/cloud_config.dart';

/// What a person is telling Anttila.dev about, as the form offers it.
enum ProblemKind {
  bug('bug', 'Something is broken'),
  idea('idea', 'An idea or a wish'),
  other('other', 'Something else');

  const ProblemKind(this.wire, this.label);

  /// The name the server knows it by.
  final String wire;
  final String label;
}

/// One Report a problem. Only what the person typed is in it, with the app,
/// its version and the platform; an email address only if they gave one to
/// get an answer.
class ProblemReport {
  const ProblemReport({
    required this.app,
    required this.kind,
    required this.message,
    this.appVersion,
    this.platform,
    this.email,
  });

  final String app;
  final ProblemKind kind;
  final String message;
  final String? appVersion;
  final String? platform;
  final String? email;

  Map<String, Object?> toJson() => {
    'app': app,
    'kind': kind.wire,
    'message': message,
    'app_version': appVersion,
    'platform': platform,
    'email': email,
  };
}

class ProblemReportException implements Exception {
  const ProblemReportException({this.tooMany = false});

  /// The sender filed the most reports an hour allows.
  final bool tooMany;

  @override
  String toString() => tooMany
      ? 'Too many reports this hour. Try again later.'
      : 'The report could not be sent. Check your connection and try again.';
}

/// Sends reports to the Anttila.dev server's report-problem function,
/// which takes them signed in or not.
class ProblemReporter {
  ProblemReporter({Dio? dio, String? url, String? key})
    : _dio = dio ?? Dio(),
      _url = url ?? CloudConfig.url,
      _key = key ?? CloudConfig.key;

  final Dio _dio;
  final String _url;
  final String _key;

  bool get isAvailable => _url.isNotEmpty;

  Future<void> send(ProblemReport report) async {
    try {
      await _dio.post<Object?>(
        '$_url/functions/v1/report-problem',
        data: report.toJson(),
        options: Options(
          headers: {if (_key.isNotEmpty) 'apikey': _key},
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
    } on DioException catch (e) {
      throw ProblemReportException(tooMany: e.response?.statusCode == 429);
    }
  }
}
