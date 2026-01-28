import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ai_novel_translator/services/http_client_service.dart';
import 'package:ai_novel_translator/services/app_logger.dart';

/// Provider for HTTP client service
final httpClientServiceProvider = Provider<HttpClientService>((ref) {
  return HttpClientService();
});

/// Provider for app logger
final appLoggerProvider = Provider<AppLogger>((ref) {
  return AppLogger();
});