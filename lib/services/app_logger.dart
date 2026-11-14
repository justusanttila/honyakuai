import 'dart:async';
import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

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
      ),
      level: Level.debug, // Can be changed based on environment
      output: _ConsoleAndFile(),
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
    final argsStr =
        args != null && args.isNotEmpty ? ' with args: ${args.join(', ')}' : '';
    _logger.d('➡️ Entering method: $methodName$argsStr');
  }

  /// Log method exit
  void logMethodExit(String methodName, [dynamic result]) {
    final resultStr = result != null ? ' with result: $result' : '';
    _logger.d('⬅️ Exiting method: $methodName$resultStr');
  }

  /// Log API request
  void logApiRequest(String method, String url,
      {Map<String, dynamic>? headers, dynamic body}) {
    _logger.d('🌐 API Request: $method $url');
    if (headers != null && headers.isNotEmpty) {
      _logger.d('📋 Headers: $headers');
    }
    if (body != null) {
      _logger.d('📤 Body: $body');
    }
  }

  /// Log API response
  void logApiResponse(String method, String url, int statusCode,
      {dynamic data}) {
    _logger.d('✅ API Response: $method $url - Status: $statusCode');
    if (data != null) {
      _logger.d('📥 Data: $data');
    }
  }

  /// Log API error
  void logApiError(String method, String url, dynamic error,
      {int? statusCode}) {
    final statusStr = statusCode != null ? ' (Status: $statusCode)' : '';
    _logger.e('❌ API Error: $method $url$statusStr', error: error);
  }

  /// Log database operation
  void logDatabaseOperation(String operation, String table,
      {Map<String, dynamic>? data}) {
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

/// Prints to the console and keeps a copy in [LogFile].
class _ConsoleAndFile extends LogOutput {
  final _console = ConsoleOutput();

  @override
  void output(OutputEvent event) {
    _console.output(event);
    LogFile.instance.add(event.origin);
  }
}

/// The app's log on disk, so a run that failed with nobody watching can be
/// looked at afterwards (Settings > Diagnostics > Copy log). One line per
/// entry, long messages cut short, API keys masked; the file is rotated at
/// [_maxBytes], keeping one older file.
class LogFile {
  LogFile._();

  static final LogFile instance = LogFile._();

  static const _maxBytes = 1000000;
  static const _maxMessage = 2000;

  File? _file;
  final List<String> _pending = [];
  bool _writing = false;

  /// Where the log is kept, once [open] has run.
  String? get path => _file?.path;

  /// Opens the log in the app's support folder. Entries made before this
  /// are kept and written then.
  Future<void> open() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}logs'
          '${Platform.pathSeparator}honyakuai.log');
      await file.parent.create(recursive: true);
      _file = file;
      unawaited(_flush());
    } on Object {
      // No log file (tests, odd platforms): the console still has it all.
    }
  }

  void add(LogEvent event) {
    final buffer = StringBuffer()
      ..write(event.time.toIso8601String())
      ..write(' ')
      ..write(event.level.name.toUpperCase())
      ..write(' ')
      ..write(_clip('${event.message}'));
    if (event.error != null) buffer.write(' | ${_clip('${event.error}')}');
    _pending.add(mask(buffer.toString().replaceAll('\n', ' ⏎ ')));
    if (_pending.length > 5000) _pending.removeRange(0, 1000);
    if (_file != null) unawaited(_flush());
  }

  static String _clip(String text) => text.length <= _maxMessage
      ? text
      : '${text.substring(0, _maxMessage)}… (${text.length} chars)';

  /// Hides what looks like an API key.
  static String mask(String line) => line
      .replaceAll(RegExp(r'\b(sk|xai|or|ak)-[A-Za-z0-9_\-]{12,}'), '[key]')
      .replaceAllMapped(
        RegExp(r'(Bearer\s+|x-api-key["\x27:=\s]+)[A-Za-z0-9_\-.]{12,}',
            caseSensitive: false),
        (m) => '${m[1]}[key]',
      );

  Future<void> _flush() async {
    final file = _file;
    if (file == null || _writing) return;
    _writing = true;
    try {
      while (_pending.isNotEmpty) {
        final text = '${_pending.join('\n')}\n';
        _pending.clear();
        if (await file.exists() && await file.length() > _maxBytes) {
          final older = File('${file.path}.1');
          if (await older.exists()) await older.delete();
          await file.rename(older.path);
        }
        await file.writeAsString(text, mode: FileMode.append);
      }
    } on Object {
      // Losing log lines must never break the app.
    } finally {
      _writing = false;
    }
  }

  /// The newest part of the log, older file first, at most [maxChars].
  Future<String> read({int maxChars = 400000}) async {
    final file = _file;
    if (file == null) return '';
    await _flush();
    final parts = <String>[];
    for (final f in [File('${file.path}.1'), file]) {
      if (await f.exists()) parts.add(await f.readAsString());
    }
    final all = parts.join();
    return all.length <= maxChars ? all : all.substring(all.length - maxChars);
  }
}
