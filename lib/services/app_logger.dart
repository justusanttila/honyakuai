import 'package:logger/logger.dart';

/// Application logger service
class AppLogger {
  static final AppLogger _instance = AppLogger._internal();
  late final Logger _logger;

  factory AppLogger() {
    return _instance;
  }

  AppLogger._internal() {
    _logger = Logger(
      printer: PrettyPrinter(
        methodCount: 2,
        errorMethodCount: 8,
        lineLength: 120,
        colors: true,
        printEmojis: true,
        printTime: true,
      ),
      level: Level.debug, // Can be changed based on environment
    );
  }

  /// Debug level logging
  void d(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.d(message, error: error, stackTrace: stackTrace);
  }

  /// Info level logging
  void i(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.i(message, error: error, stackTrace: stackTrace);
  }

  /// Warning level logging
  void w(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.w(message, error: error, stackTrace: stackTrace);
  }

  /// Error level logging
  void e(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.e(message, error: error, stackTrace: stackTrace);
  }

  /// WTF level logging (severe errors)
  void wtf(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.f(message, error: error, stackTrace: stackTrace);
  }

  /// Log method entry
  void logMethodEntry(String methodName, [List<dynamic>? args]) {
    final argsStr = args != null && args.isNotEmpty
        ? ' with args: ${args.join(', ')}'
        : '';
    _logger.d('➡️ Entering method: $methodName$argsStr');
  }

  /// Log method exit
  void logMethodExit(String methodName, [dynamic result]) {
    final resultStr = result != null ? ' with result: $result' : '';
    _logger.d('⬅️ Exiting method: $methodName$resultStr');
  }

  /// Log API request
  void logApiRequest(String method, String url, {Map<String, dynamic>? headers, dynamic body}) {
    _logger.d('🌐 API Request: $method $url');
    if (headers != null && headers.isNotEmpty) {
      _logger.d('📋 Headers: $headers');
    }
    if (body != null) {
      _logger.d('📤 Body: $body');
    }
  }

  /// Log API response
  void logApiResponse(String method, String url, int statusCode, {dynamic data}) {
    _logger.d('✅ API Response: $method $url - Status: $statusCode');
    if (data != null) {
      _logger.d('📥 Data: $data');
    }
  }

  /// Log API error
  void logApiError(String method, String url, dynamic error, {int? statusCode}) {
    final statusStr = statusCode != null ? ' (Status: $statusCode)' : '';
    _logger.e('❌ API Error: $method $url$statusStr', error: error);
  }

  /// Log database operation
  void logDatabaseOperation(String operation, String table, {Map<String, dynamic>? data}) {
    _logger.d('💾 DB $operation: $table');
    if (data != null && data.isNotEmpty) {
      _logger.d('📊 Data: $data');
    }
  }

  /// Log performance timing
  void logPerformance(String operation, Duration duration) {
    _logger.i('⚡ Performance: $operation took ${duration.inMilliseconds}ms');
  }

  /// Log user action
  void logUserAction(String action, {Map<String, dynamic>? metadata}) {
    _logger.i('👤 User Action: $action');
    if (metadata != null && metadata.isNotEmpty) {
      _logger.d('📋 Metadata: $metadata');
    }
  }

  /// Get the underlying logger instance for advanced usage
  Logger get logger => _logger;
}