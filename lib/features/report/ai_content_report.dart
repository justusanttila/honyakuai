import 'package:dio/dio.dart';

import '../account/domain/cloud_config.dart';

/// Why a person reports AI output, as the report form offers it.
enum AiContentReason {
  sexual('sexual', 'Sexual content'),
  violent('violent', 'Violence or gore'),
  hateful('hateful', 'Hate speech'),
  harassment('harassment', 'Harassment or bullying'),
  selfHarm('self_harm', 'Self-harm'),
  illegal('illegal', 'Illegal activity'),
  other('other', 'Something else');

  const AiContentReason(this.wire, this.label);

  /// The name the server knows it by.
  final String wire;
  final String label;
}

/// One report of AI output. Only what the person typed or pasted into the
/// form is in it, with what app, version and model wrote it; nothing is
/// taken from their books.
class AiContentReport {
  const AiContentReport({
    required this.app,
    required this.reason,
    this.appVersion,
    this.platform,
    this.provider,
    this.model,
    this.content,
    this.note,
  });

  final String app;
  final AiContentReason reason;
  final String? appVersion;
  final String? platform;
  final String? provider;
  final String? model;
  final String? content;
  final String? note;

  Map<String, Object?> toJson() => {
    'app': app,
    'reason': reason.wire,
    'app_version': appVersion,
    'platform': platform,
    'provider': provider,
    'model': model,
    'content': content,
    'note': note,
  };
}

class AiContentReportException implements Exception {
  const AiContentReportException({this.tooMany = false});

  /// The sender filed the most reports an hour allows.
  final bool tooMany;

  @override
  String toString() => tooMany
      ? 'Too many reports this hour. Try again later.'
      : 'The report could not be sent. Check your connection and try again.';
}

/// Sends reports to the Anttila.dev server's report-ai-content function,
/// which takes them signed in or not.
class AiContentReporter {
  AiContentReporter({Dio? dio, String? url, String? key})
    : _dio = dio ?? Dio(),
      _url = url ?? CloudConfig.url,
      _key = key ?? CloudConfig.key;

  final Dio _dio;
  final String _url;
  final String _key;

  bool get isAvailable => _url.isNotEmpty;

  Future<void> send(AiContentReport report) async {
    try {
      await _dio.post<Object?>(
        '$_url/functions/v1/report-ai-content',
        data: report.toJson(),
        options: Options(
          headers: {if (_key.isNotEmpty) 'apikey': _key},
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
    } on DioException catch (e) {
      throw AiContentReportException(tooMany: e.response?.statusCode == 429);
    }
  }
}
